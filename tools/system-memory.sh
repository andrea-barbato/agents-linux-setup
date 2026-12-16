#!/bin/bash
# system-memory.sh — rete di sicurezza contro i blocchi da memoria esaurita (sudo).
#
# PROBLEMA: con 16 GB di RAM basta una suite di test con 10 worker da 1-1,5 GB (lanciata da un agent o a
#   mano): swap su disco piena, minuti di PC bloccato, poi il kernel uccide browser, VS Code e infine un
#   worker. Il kernel interviene solo a RAM *e* swap piene: troppo tardi, e senza distinguere.
#
# LIVELLI (questo e' l'ultimo, vale per qualunque processo):
#   1. nei progetti: worker dei test calcolati sulla memoria disponibile, test solo dei file cambiati
#   2. agent-memory.sh: tetto di memoria per sessione di Claude Code + hook che ferma i comandi
#      pesanti con meno di 512 MB liberi (senza sudo)
#   3. QUESTO SCRIPT: zram + earlyoom + sysctl
#
# COSA FA (tutto reversibile):
#   1. zram      — compressed swap in RAM (zstd, as big as the RAM, at most 8 GB) with a higher priority
#                  than the swap on disk: 10-50 times faster, memory pressure does not freeze the desktop.
#   2. earlyoom  — quando RAM disponibile <= 8% E swap libera <= 50% uccide UN processo (SIGTERM; a
#                  4%/25% SIGKILL). Politica EARLYOOM_POLICY:
#                    desktop-first (pc):     prima browser, pgAdmin, VS Code; node neutro
#                    agents-first (server):  prima il worker node piu' grosso
#                  Non tocca mai: claude, codex, editor, shell del desktop, terminale, systemd/dbus/
#                  pipewire, docker, postgres, sshd. Notifica sul desktop a ogni processo ucciso.
#   3. sysctl    — parametri della memoria virtuale adatti alla zram (swappiness, page-cluster, ...).
#   4. swap on HDD — a swap file or partition on a spinning disk is turned off and taken out of
#                  /etc/fstab (a swap file is deleted). With zram it only adds minutes of freezing, and it
#                  inflates the total swap, so earlyoom ("swap free <= 50%") acts too late. Kept on
#                  SSD/NVMe, when hibernation is configured (resume=), and with KEEP_DISK_SWAP=1.
#
# USO:  ./system-memory.sh          applica (idempotente; chiede la password di sudo)
#       ./system-memory.sh --check  solo diagnosi, non modifica niente
#       EARLYOOM_POLICY=agents-first ./system-memory.sh
#       KEEP_DISK_SWAP=1 ./system-memory.sh   keep the swap on an HDD
# Va lanciato in un terminale vero (sudo deve poter chiedere la password).
#
# ROLLBACK:
#   sudo apt purge earlyoom systemd-zram-generator
#   sudo rm /etc/systemd/zram-generator.conf /etc/sysctl.d/90-memory-pressure.conf /usr/local/bin/earlyoom-notify
#   sudo sysctl --system && reboot
#   swap on HDD: put back the swap line of /etc/fstab (copy in /etc/fstab.before-agents-pc-setup, or .before-agents-linux-setup on PCs set up before);
#   for Ubuntu's swap file: sudo fallocate -l 4G /swap.img && sudo chmod 600 /swap.img
#   && sudo mkswap /swap.img && sudo swapon -a

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

ZRAM_CONF="/etc/systemd/zram-generator.conf"
SYSCTL_CONF="/etc/sysctl.d/90-memory-pressure.conf"
EARLYOOM_DEFAULT="/etc/default/earlyoom"
NEEDS_REBOOT=0

# Il regex e' confrontato con /proc/PID/comm (max 15 caratteri): "Isolated Web Co" e' Firefox.
EARLYOOM_POLICY="${EARLYOOM_POLICY:-desktop-first}"
EARLYOOM_AVOID='^(claude|codex.*|agy|copilot|gnome-text-edit|gedit|mousepad|gnome-shell|xfwm4|xfce4-session|Xorg|Xwayland|Xvnc|gnome-terminal-|xfce4-terminal|tmux.*|systemd.*|dbus-.*|pipewire.*|wireplumber|dockerd|containerd.*|postgres|sshd)$'
case "$EARLYOOM_POLICY" in
    desktop-first) EARLYOOM_PREFER='^(chrome|msedge|brave|firefox-bin|Isolated Web Co|Web Content|pgadmin4|code)$' ;;
    agents-first)  EARLYOOM_PREFER='^(node|code|pgadmin4|chrome)$' ;;
    *) echo "❌ $(t "Unknown EARLYOOM_POLICY: $EARLYOOM_POLICY (desktop-first or agents-first)" "EARLYOOM_POLICY sconosciuta: $EARLYOOM_POLICY (desktop-first o agents-first)")"; exit 1 ;;
esac
# -m = RAM disponibile in %, -s = swap libera in % (devono valere ENTRAMBE); prima cifra SIGTERM,
# seconda SIGKILL. -N: script dopo ogni kill (notifica). -r 0: niente report periodici nel journal.
NOTIFY_SCRIPT="/usr/local/bin/earlyoom-notify"
EARLYOOM_ARGS_WANTED="-m 8,4 -s 50,25 -r 0 -N $NOTIFY_SCRIPT --prefer '$EARLYOOM_PREFER' --avoid '$EARLYOOM_AVOID'"

# earlyoom gira come root senza bus di sessione: manda la notifica a ogni sessione utente attiva.
# Il testo e' lo script da scrivere: le variabili si espandono quando gira lui. La notifica e' nella
# lingua scelta adesso (cambiando lingua lo script si riscrive).
NOTIFY_TITLE="$(t "earlyoom: out of memory" "earlyoom: memoria esaurita")"
# shellcheck disable=SC2016
NOTIFY_BODY="$(t 'Closed ${EARLYOOM_NAME:-?} (pid ${EARLYOOM_PID:-?}) to keep the system from freezing.' \
                 'Chiuso ${EARLYOOM_NAME:-?} (pid ${EARLYOOM_PID:-?}) per evitare il blocco del sistema.')"
# shellcheck disable=SC2016
NOTIFY_SCRIPT_WANTED='#!/bin/bash
# Scritto da agents-pc-setup/tools/system-memory.sh — chiamato da earlyoom (-N) dopo ogni kill.
# Variabili date da earlyoom: EARLYOOM_PID EARLYOOM_NAME EARLYOOM_UID EARLYOOM_CMDLINE
for bus in /run/user/*/bus; do
    uid=$(basename "$(dirname "$bus")")
    user=$(id -nu "$uid" 2>/dev/null) || continue
    sudo -u "$user" DBUS_SESSION_BUS_ADDRESS="unix:path=$bus" \
        notify-send -u critical -i dialog-warning "'"$NOTIFY_TITLE"'" \
        "'"$NOTIFY_BODY"'" \
        >/dev/null 2>&1 || true
done
'

# zram as big as the RAM, at most 8 GB: on 16 GB and more it is the same 8 GB as before (ram / 2), on a
# small PC (4-8 GB) it is what keeps it usable; zstd compresses ~3:1, so it costs about a third of that.
ZRAM_CONF_WANTED="# Scritto da agents-pc-setup/tools/system-memory.sh
[zram0]
zram-size = min(ram, 8192)
compression-algorithm = zstd
swap-priority = 100
"

# I sysctl DIPENDONO dalla zram: swappiness 100 ha senso solo con la swap compressa in RAM. Senza
# zram renderebbe piu' aggressivo lo scambio verso la swap su disco: il problema da evitare.
zram_active() {
    swapon --show=NAME --noheadings 2>/dev/null | grep '^/dev/zram0$' >/dev/null
}

sysctl_wanted() {
    if zram_active; then
        printf '%s' "# Scritto da agents-pc-setup/tools/system-memory.sh — zram ATTIVA
# La swap compressa in RAM costa poco: si puo' scambiare piu' volentieri.
vm.swappiness = 100
# zram non beneficia del readahead della swap su disco.
vm.page-cluster = 0
# Evita che il kernel reclami memoria a scatti (predefinito 15000).
vm.watermark_boost_factor = 0
# Inizia a reclamare un po' prima e in modo piu' graduale (predefinito 10).
vm.watermark_scale_factor = 125
"
    else
        printf '%s' "# Scritto da agents-pc-setup/tools/system-memory.sh — zram NON attiva: swappiness prudente
# Con la sola swap su disco alzare la swappiness peggiora i blocchi: si resta al predefinito.
vm.swappiness = 60
vm.page-cluster = 3
# Reclamo piu' graduale: utile in ogni caso, non dipende dalla zram.
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
"
    fi
}

is_installed() {
    dpkg-query -W -f='${Status}\n' "$1" 2>/dev/null | grep 'install ok installed' >/dev/null
}

file_matches() {  # $1 = percorso, $2 = contenuto atteso
    [ -f "$1" ] && [ "$(cat "$1")" = "$(printf '%s' "$2")" ]
}

ensure_universe() {
    if LC_ALL=C apt-cache policy earlyoom 2>/dev/null | grep 'Candidate: [^(]' >/dev/null; then
        return
    fi
    echo "📦 $(t "Enabling the universe repository..." "Abilito il repository universe...")"
    command -v add-apt-repository >/dev/null 2>&1 || sudo apt-get install -y -q software-properties-common
    sudo add-apt-repository -y universe
    sudo apt-get update -q
}

ensure_notify_script() {
    if file_matches "$NOTIFY_SCRIPT" "$NOTIFY_SCRIPT_WANTED"; then
        echo "✅ $(t "notification script already there" "script di notifica gia' presente") ($NOTIFY_SCRIPT)"
        return
    fi
    echo "⚙️  $(t Writing Scrivo) $NOTIFY_SCRIPT..."
    printf '%s' "$NOTIFY_SCRIPT_WANTED" | sudo tee "$NOTIFY_SCRIPT" >/dev/null
    sudo chmod 755 "$NOTIFY_SCRIPT"
}

ensure_earlyoom() {
    local current_args=""
    if ! is_installed earlyoom; then
        echo "🧱 $(t Installing Installo) earlyoom..."
        sudo apt-get install -y -q earlyoom
    else
        echo "✅ earlyoom $(t "already installed" "gia' installato")"
    fi
    if [ -f "$EARLYOOM_DEFAULT" ]; then
        current_args=$(grep -E '^EARLYOOM_ARGS=' "$EARLYOOM_DEFAULT" | tail -1 | sed -E 's/^EARLYOOM_ARGS=//; s/^"(.*)"$/\1/')
    fi
    if [ "$current_args" = "$EARLYOOM_ARGS_WANTED" ]; then
        echo "✅ earlyoom $(t "already configured" "gia' configurato") ($EARLYOOM_POLICY)"
    else
        echo "⚙️  $(t "Configuring earlyoom ($EARLYOOM_POLICY) in" "Configuro earlyoom ($EARLYOOM_POLICY) in") $EARLYOOM_DEFAULT..."
        if [ -f "$EARLYOOM_DEFAULT" ] && grep -q '^EARLYOOM_ARGS=' "$EARLYOOM_DEFAULT"; then
            sudo sed -i -E "s|^EARLYOOM_ARGS=.*|EARLYOOM_ARGS=\"${EARLYOOM_ARGS_WANTED//|/\\|}\"|" "$EARLYOOM_DEFAULT"
        else
            printf 'EARLYOOM_ARGS="%s"\n' "$EARLYOOM_ARGS_WANTED" | sudo tee -a "$EARLYOOM_DEFAULT" >/dev/null
        fi
        sudo systemctl restart earlyoom
    fi
    sudo systemctl enable --now earlyoom >/dev/null 2>&1 || true
}

ensure_zram() {
    if ! is_installed systemd-zram-generator; then
        echo "🧱 $(t Installing Installo) systemd-zram-generator..."
        sudo apt-get install -y -q systemd-zram-generator
    else
        echo "✅ systemd-zram-generator $(t "already installed" "gia' installato")"
    fi
    local resized=0
    if file_matches "$ZRAM_CONF" "$ZRAM_CONF_WANTED"; then
        echo "✅ zram $(t "already configured" "gia' configurata") ($ZRAM_CONF)"
    else
        # only the comment changed (e.g. the name of the project): no new size, no reboot to announce
        if [ "$(grep -v '^#' "$ZRAM_CONF" 2>/dev/null)" != "$(printf '%s' "$ZRAM_CONF_WANTED" | grep -v '^#')" ]; then
            resized=1
        fi
        echo "⚙️  $(t Writing Scrivo) $ZRAM_CONF..."
        printf '%s' "$ZRAM_CONF_WANTED" | sudo tee "$ZRAM_CONF" >/dev/null
        sudo systemctl daemon-reload
    fi
    if zram_active; then
        echo "✅ zram0 $(t active attiva)"
        # resizing a zram in use means swapping it off first: the new size waits for the reboot
        if [ "$resized" -eq 1 ]; then
            echo "   ℹ️ $(t "new zram size from the next reboot" "nuova dimensione della zram dal prossimo riavvio")"
            NEEDS_REBOOT=1
        fi
        return
    fi
    echo "🚀 $(t "Turning on zram0..." "Attivo zram0...")"
    sudo systemctl start systemd-zram-setup@zram0.service || true
    # la registrazione come swap arriva subito dopo lo start: senza questa attesa i sysctl leggerebbero
    # lo stato vecchio e scriverebbero il profilo prudente su un PC che la zram ce l'ha
    for _ in $(seq 1 20); do
        zram_active && break
        sleep 0.5
    done
    if zram_active; then
        echo "✅ zram0 $(t active attiva) ($(swapon --show=NAME,SIZE,PRIO --noheadings | awk '$1=="/dev/zram0"{print $2" prio "$3}'))"
        # earlyoom ha letto la swap totale all'avvio: con la zram nuova la rilegge
        if systemctl is-active --quiet earlyoom; then
            sudo systemctl restart earlyoom
        fi
    else
        echo "⚠️ $(t "zram0 not active after 10 s: it will be active after the next reboot." "zram0 non attiva dopo 10 s: sara' attiva al prossimo riavvio.")"
        NEEDS_REBOOT=1
    fi
}

ensure_sysctl() {
    local wanted
    wanted=$(sysctl_wanted)
    if ! zram_active; then
        echo "   ⚠️ $(t "zram NOT active: writing swappiness 60, not 100. Run the script again after the reboot." "zram NON attiva: scrivo swappiness 60, non 100. Rilancia lo script dopo il riavvio.")"
    fi
    if file_matches "$SYSCTL_CONF" "$wanted"; then
        echo "✅ sysctl $(t "already configured" "gia' configurati") ($SYSCTL_CONF)"
        return
    fi
    echo "⚙️  $(t Writing Scrivo) $SYSCTL_CONF..."
    printf '%s' "$wanted" | sudo tee "$SYSCTL_CONF" >/dev/null
    sudo sysctl -q -p "$SYSCTL_CONF"
}

# --- swap on a spinning disk (HDD) ------------------------------------------------------------------
FSTAB=/etc/fstab
FSTAB_BACKUP=/etc/fstab.before-agents-pc-setup

resolve_dev() {  # first field of fstab, or a name from swapon -> real path (prints nothing if unknown)
    case "$1" in
        UUID=*)      readlink -f "/dev/disk/by-uuid/${1#UUID=}" 2>/dev/null || true ;;
        LABEL=*)     readlink -f "/dev/disk/by-label/${1#LABEL=}" 2>/dev/null || true ;;
        PARTUUID=*)  readlink -f "/dev/disk/by-partuuid/${1#PARTUUID=}" 2>/dev/null || true ;;
        PARTLABEL=*) readlink -f "/dev/disk/by-partlabel/${1#PARTLABEL=}" 2>/dev/null || true ;;
        /*)          readlink -f "$1" 2>/dev/null || true ;;
    esac
}

disk_swaps() {  # every swap that is not zram, active or in fstab: one real path per line
    local s
    {
        swapon --show=NAME --noheadings 2>/dev/null || true
        awk '$1 !~ /^#/ && $3 == "swap" {print $1}' "$FSTAB" 2>/dev/null || true
    } | while IFS= read -r s; do
        if [ -n "$s" ]; then resolve_dev "$s"; fi
    done | grep -v '^/dev/zram' | sort -u || true
}

swap_active() {  # $1 = real path
    local n list=""
    while IFS= read -r n; do
        list+="$(resolve_dev "$n")"$'\n'
    done < <(swapon --show=NAME --noheadings 2>/dev/null || true)
    grep -qxF "$1" <<< "$list"
}

on_hdd() {  # $1 = swap file or block device: true if it sits on a spinning disk
    local src="$1"
    if [ -f "$1" ]; then
        src=$(findmnt -no SOURCE -T "$1" 2>/dev/null | sed 's/\[.*//')   # btrfs: /dev/sda2[/@swap]
    fi
    [ -b "$src" ] || return 1
    # -s walks from the device to its disks (through LVM, LUKS, RAID): HDD if one of them rotates
    lsblk -nso TYPE,ROTA "$src" 2>/dev/null | awk '$1 == "disk" && $2 == 1 {f = 1} END {exit !f}'
}

hibernation_configured() {  # a resume device means the swap on disk is needed for hibernation
    grep -qE '(^| )resume=' /proc/cmdline 2>/dev/null && return 0
    [ -r /sys/power/resume ] && [ "$(cat /sys/power/resume)" != "0:0" ]
}

swap_fits_in_ram() {  # $1 = real path of an active swap: can swapoff bring its pages back to RAM?
    local n u used_kb=0 avail_kb
    while read -r n u; do
        if [ "$(resolve_dev "$n")" = "$1" ]; then used_kb=$((u / 1024)); fi
    done < <(swapon --show=NAME,USED --bytes --noheadings 2>/dev/null || true)
    avail_kb=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
    [ $(( used_kb + 262144 )) -le "${avail_kb:-0}" ]   # 256 MB to spare
}

fstab_comment_out() {  # $1 = real path: comment out the swap lines of fstab that point to it
    local line f1 f3 tmp changed=0
    tmp=$(mktemp)
    while IFS= read -r line || [ -n "$line" ]; do
        f1="" f3=""
        read -r f1 _ f3 _ <<< "$line" || true
        if [ "$f3" = swap ] && [[ "$f1" != \#* ]] && [ "$(resolve_dev "$f1")" = "$1" ]; then
            printf '# agents-pc-setup %s: swap on HDD turned off (zram instead)\n# %s\n' "$(date +%F)" "$line"
            changed=1
        else
            printf '%s\n' "$line"
        fi
    done < "$FSTAB" > "$tmp"
    if [ "$changed" -eq 1 ]; then
        # one copy of the original only (also the one made under the old name, agents-linux-setup)
        [ -e "$FSTAB_BACKUP" ] || [ -e /etc/fstab.before-agents-linux-setup ] || sudo cp -p "$FSTAB" "$FSTAB_BACKUP"
        sudo cp "$tmp" "$FSTAB"
        echo "   $(t "commented out in" "commentata in") $FSTAB ($(t copy copia): $FSTAB_BACKUP)"
    fi
    rm -f "$tmp"
}

ensure_no_hdd_swap() {
    local s removed=0
    if [ "${KEEP_DISK_SWAP:-0}" = 1 ]; then
        echo "ℹ️  $(t "KEEP_DISK_SWAP=1: swap on disk left as it is" "KEEP_DISK_SWAP=1: swap su disco lasciata com'e'")"
        return
    fi
    if ! zram_active; then
        echo "ℹ️  $(t "zram not active yet: swap on disk kept (run the script again after the reboot)" \
                     "zram non ancora attiva: swap su disco tenuta (rilancia lo script dopo il riavvio)")"
        return
    fi
    while IFS= read -r s; do
        [ -n "$s" ] || continue
        if [ ! -e "$s" ]; then
            continue
        elif ! on_hdd "$s"; then
            echo "✅ $(t "swap on disk" "swap su disco") $s: $(t "not on an HDD, kept" "non su HDD, tenuta")"
            continue
        elif hibernation_configured; then
            echo "ℹ️  $(t "swap on HDD $s kept: hibernation is configured (resume=)" "swap su HDD $s tenuta: e' configurata l'ibernazione (resume=)")"
            continue
        fi
        if swap_active "$s"; then
            if ! swap_fits_in_ram "$s"; then
                echo "⚠️ $(t "swap on HDD $s: too much in use to turn it off now; run the script again later" \
                            "swap su HDD $s: troppo usata per spegnerla adesso; rilancia lo script piu' tardi")"
                continue
            fi
            echo "⚙️  $(t "Turning off the swap on HDD" "Spengo la swap su HDD") $s..."
            sudo swapoff "$s"
        fi
        fstab_comment_out "$s"
        if [ -f "$s" ]; then
            sudo rm -f "$s"
            echo "   $(t "file deleted" "file cancellato"): $s"
        fi
        echo "✅ $(t "swap on HDD removed" "swap su HDD tolta"): $s"
        removed=1
    done < <(disk_swaps)
    if [ "$removed" -eq 1 ]; then
        sudo systemctl daemon-reload   # the fstab generator drops the .swap unit
        # earlyoom works in % of the total swap, which has just changed
        if systemctl is-active --quiet earlyoom; then sudo systemctl restart earlyoom; fi
    fi
}

print_summary() {
    local kills eo_kills s
    echo "------------------------------------------------"
    echo "📋 $(t "MEMORY SUMMARY" "RIEPILOGO MEMORIA")"
    echo "------------------------------------------------"
    free -h
    echo
    t "Active swap (zram must have a higher PRIO than the swap on disk):" "Swap attive (zram deve avere PRIO piu' alta della swap su disco):"; echo
    swapon --show || true
    while IFS= read -r s; do
        if [ -n "$s" ] && swap_active "$s" && on_hdd "$s"; then
            echo "⚠️ $(t "swap on HDD still active" "swap su HDD ancora attiva"): $s"
        fi
    done < <(disk_swaps)
    echo
    if is_installed earlyoom; then
        echo "earlyoom: $(systemctl is-active earlyoom 2>/dev/null || t inactive inattivo)"
        grep -E '^EARLYOOM_ARGS=' "$EARLYOOM_DEFAULT" 2>/dev/null || echo "  ($(t "default arguments" "argomenti predefiniti"))"
    else
        echo "earlyoom: $(t "NOT installed" "NON installato")"
    fi
    echo "$(t "zram active" "zram attiva"): $(zram_active && t yes si || echo NO)"
    echo "sysctl:"
    sysctl vm.swappiness vm.page-cluster vm.watermark_boost_factor vm.watermark_scale_factor 2>/dev/null | sed 's/^/  /'
    if zram_active && [ -f "$SYSCTL_CONF" ] && ! file_matches "$SYSCTL_CONF" "$(sysctl_wanted)"; then
        echo "  ⚠️ $(t "written when zram was not active yet: run the script again" "scritti quando la zram non era ancora attiva: rilancia lo script")"
    fi
    echo
    t "Memory pressure (PSI, % of time stalled; avg300 > 5 = struggling):" "Pressione sulla memoria (PSI, % di tempo in stallo; avg300 > 5 = sofferenza):"; echo
    sed 's/^/  /' /proc/pressure/memory 2>/dev/null || true
    echo
    t "Processes killed by the kernel for lack of memory since this boot:" "Processi uccisi dal kernel per memoria esaurita da questo avvio:"; echo
    kills=$(journalctl -k -b --no-pager 2>/dev/null | grep 'Out of memory: Killed process' || true)
    if [ -n "$kills" ]; then
        echo "$kills" | sed -E 's/.*Killed process ([0-9]+) \(([^)]+)\).*anon-rss:([0-9]+)kB.*/  pid \1 \2 (\3 kB)/'
    else
        echo "  $(t none nessuno)"
    fi
    t "Processes closed by earlyoom since this boot:" "Processi chiusi da earlyoom da questo avvio:"; echo
    # solo quelli veri: all'avvio earlyoom stampa la sua configurazione ("sending SIGTERM when ...")
    eo_kills=$(journalctl -b -u earlyoom --no-pager 2>/dev/null | grep -E 'sending SIG(TERM|KILL) to process [0-9]+' || true)
    if [ -n "$eo_kills" ]; then
        echo "$eo_kills" | sed -E 's/.*(sending SIG[A-Z]+ to process [0-9]+[^,]*).*/  \1/'
    else
        echo "  $(t none nessuno)"
    fi
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    echo "🔍 $(t "Check only: no changes." "Solo controllo: nessuna modifica.")"
    print_summary
    exit 0
fi

echo "🛠️ $(t "Protection against running out of memory (zram, earlyoom, sysctl)..." "Protezione dalla memoria esaurita (zram, earlyoom, sysctl)...")"
sudo -v
ensure_universe
ensure_notify_script
ensure_earlyoom
ensure_zram
ensure_no_hdd_swap
ensure_sysctl
print_summary
if [ "$NEEDS_REBOOT" -eq 1 ]; then
    echo "⚠️ $(t "Reboot recommended: zram turns on or gets its new size." "Riavvio consigliato: la zram si attiva o prende la nuova dimensione.")"
else
    echo "✅ $(t "Done, no reboot needed." "Fatto, nessun riavvio richiesto.")"
fi
