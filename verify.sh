#!/bin/bash
# verify.sh — controlla, sezione per sezione, che questo PC sia come lo lascia setup.sh. Solo lettura:
# niente sudo, nessuna modifica. ✅ a posto, ⚠️ da guardare, ❌ manca; ℹ️ = scelta non fatta o facoltativa.
# Le sezioni che hai saltato (scelte in ~/.config/agents-pc-setup/scelte) sono solo segnalate.
#
# Uso:  ./verify.sh              tutto
#       ./verify.sh NOME...      solo quelle sezioni (base desktop browser terminal protections
#                                remote-access agents programs remote-desktop logins)
# Lingua: quella scelta nel setup, o LINUX_SETUP_LANG=en|it dall'ambiente.

# Niente -e: un controllo che non passa deve dare ❌, non fermare la verifica.
# v_ok, v_warn e v_ko tornano sempre 0, quindi "prova && v_ok ... || v_ko ..." e' un if/else.
# shellcheck disable=SC2015
set -uo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# read only: lib/common.sh must not move the config folder of the old name
SOLA_LETTURA=1
# shellcheck source=lib/common.sh
. "$QUI/lib/common.sh"

TUTTE=(base desktop browser terminal protections remote-access agents programs remote-desktop logins)

# come i messaggi di lib/common.sh: "english" "italiano" (un testo solo vale per tutte e due)
N_OK=0 N_AVVISI=0 N_KO=0
v_ok()   { echo "✅ $(t "$@")"; N_OK=$((N_OK + 1)); }
v_warn() { echo "⚠️ $(t "$@")"; N_AVVISI=$((N_AVVISI + 1)); }
v_ko()   { echo "❌ $(t "$@")"; N_KO=$((N_KO + 1)); }
v_info() { echo "ℹ️  $(t "$@")"; }

uso() {
    if [ "$LINGUA" = it ]; then
        cat <<EOF
verify.sh — controlla, sezione per sezione, che questo PC sia come lo lascia setup.sh. Solo lettura:
niente sudo, nessuna modifica. ✅ a posto, ⚠️ da guardare, ❌ manca; ℹ️ = scelta non fatta o facoltativa.
Le sezioni che hai saltato nel setup sono solo segnalate.

Uso:  ./verify.sh              tutto
      ./verify.sh NOME...      solo quelle sezioni (${TUTTE[*]})
Lingua: quella scelta nel setup, o LINUX_SETUP_LANG=en|it dall'ambiente.
EOF
    else
        cat <<EOF
verify.sh — checks, section by section, that this PC is as setup.sh leaves it. Read only: no sudo,
no changes. ✅ fine, ⚠️ to look at, ❌ missing; ℹ️ = choice not made or optional.
The sections you skipped in the setup are only reported.

Usage: ./verify.sh              everything
       ./verify.sh NAME...      only those sections (${TUTTE[*]})
Language: the one chosen in the setup, or LINUX_SETUP_LANG=en|it from the environment.
EOF
    fi
}

# strumento COMANDO ETICHETTA COMANDO_VERSIONE... — ✅ con la versione, ⚠️ se non risponde, o ❌
# The version command gets a time limit: a broken install (e.g. func stuck on its "first-time setup")
# must give ⚠️, not ✅, and must not hold up the whole check.
STRUMENTO_TIMEOUT=30
strumento() {
    local bin="$1" etichetta="$2" v rc
    shift 2
    if ha "$bin"; then
        v="$(timeout "$STRUMENTO_TIMEOUT" "$@" 2>/dev/null </dev/null)"
        rc=$?
        if [ "$rc" -eq 124 ]; then
            v_warn "$etichetta: installed, but '$*' did not answer within ${STRUMENTO_TIMEOUT}s (reinstall it)" \
                   "$etichetta: installato, ma '$*' non risponde entro ${STRUMENTO_TIMEOUT}s (va reinstallato)"
            return 0
        fi
        v="$(printf '%s\n' "$v" | head -n 1)"
        v_ok "$etichetta: ${v:-$(t installed installato)}"
    else
        v_ko "$etichetta: not found" "$etichetta: non trovato"
    fi
}

# la sezione e' stata scelta? (vuoto = mai chiesto)
scelta_sezione() { scelta "section.$1"; }

intestazione() {  # $1 nome sezione, $2 ruoli
    local s
    titolo "$1"
    if [ -n "$RUOLO" ] && [[ " $2 " != *" $RUOLO "* ]]; then
        v_info "section for the $2 role: here the role is $RUOLO" "sezione per il ruolo $2: qui il ruolo e' $RUOLO"
        return 1
    fi
    s="$(scelta_sezione "$1")"
    if [ "$s" = no ]; then
        v_info "section skipped in the setup (./setup.sh --section $1 to do it)" \
               "sezione saltata nel setup (./setup.sh --section $1 per farla)"
        return 1
    fi
    return 0
}

linger_attivo() { [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = yes ]; }
in_bashrc() { grep -qF "# >>> $1 >>>" "$HOME/.bashrc" 2>/dev/null; }

# ---------- sezioni ----------
v_sistema() {
    titolo "System" "Sistema"
    echo "   $DISTRO_NOME — $(t "Ubuntu base" "base Ubuntu") $BASE_VERSIONE ($BASE_CODENAME), $ARCH, kernel $(uname -r)"
    echo "   $(t Profile Profilo): $(p="$(scelta profilo)"; echo "${p:-$(t "not chosen" "non scelto")}") — $(t Role Ruolo): ${RUOLO:-$(t "not chosen" "non scelto")} — $(t "installed desktops" "desktop installati"): $(desktop_installati) — $(t session sessione): ${XDG_CURRENT_DESKTOP:-$(t none nessuna)}"
    if riavvio_richiesto; then
        v_warn "Reboot required by: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ' || echo 'updates')" \
               "Riavvio richiesto da: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ' || echo 'aggiornamenti')"
    else
        v_ok "No pending reboot" "Nessun riavvio in sospeso"
    fi
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) v_ok "~/.local/bin in the PATH" "~/.local/bin nel PATH" ;;
        *) v_ko "~/.local/bin is not in the PATH" "~/.local/bin non e' nel PATH" ;;
    esac
}

v_base() {
    local c mancano=()
    intestazione base "pc server" || return 0
    for c in git curl wget jq rsync zip unzip tree make gcc tmux btop ssh python3; do
        ha "$c" || mancano+=("$c")
    done
    if [ ${#mancano[@]} -eq 0 ]; then
        v_ok "basic tools (git, curl, jq, rsync, build-essential, tmux, btop, ...)" \
             "strumenti di base (git, curl, jq, rsync, build-essential, tmux, btop, ...)"
    else
        v_ko "missing: ${mancano[*]}" "mancano: ${mancano[*]}"
    fi
    strumento gh "GitHub CLI" gh --version
    if repo_configurato https://cli.github.com/packages; then
        v_ok "gh from the official GitHub repository" "gh dal repository ufficiale di GitHub"
    elif [ "$(command -v gh 2>/dev/null)" = "$HOME/.local/bin/gh" ]; then
        v_ok "gh in the home folder (~/.local/bin, without sudo)" "gh nella home (~/.local/bin, senza sudo)"
    else
        v_warn "gh does not come from the GitHub repository (the Ubuntu one is old)" \
               "gh non arriva dal repository di GitHub (quello di Ubuntu e' vecchio)"
    fi
    if ha snap || installato snapd; then
        case "$(scelta base.snap)" in
            no) v_info "snap kept (your choice)" "snap tenuto (scelta tua)" ;;
            *)  v_warn "snap still installed (./setup.sh --section base removes it)" \
                       "snap ancora installato (lo toglie ./setup.sh --section base)" ;;
        esac
    elif [ -f /etc/apt/preferences.d/nosnap.pref ]; then
        v_ok "no snap, blocked in apt" "niente snap, bloccato in apt"
    else
        v_ok "no snap" "niente snap"
    fi
    if [ "$BASE_LTS" = 1 ] && esiste_pacchetto "linux-generic-hwe-$BASE_VERSIONE"; then
        if installato "linux-generic-hwe-$BASE_VERSIONE"; then
            v_ok "HWE kernel installed" "kernel HWE installato"
        else
            v_info "HWE kernel not installed (optional)" "kernel HWE non installato (facoltativo)"
        fi
    fi
}

v_desktop() {
    local xml="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
    intestazione desktop "pc" || return 0
    if ha_xfce; then
        v_ok "XFCE installed" "XFCE installato"
    elif [ "$(scelta desktop.xfce)" = no ]; then
        v_info "XFCE not chosen: the rest of the section is not needed" "XFCE non scelto: il resto della sezione non serve"
        return 0
    else
        v_ko "XFCE not installed" "XFCE non installato"
    fi
    # the block of the old name (agents-linux-setup) counts too: the next setup renames it
    if grep -qE "^# >>> agents-(pc|linux)-setup xsessionrc >>>" "$HOME/.xsessionrc" 2>/dev/null; then
        v_ok "~/.xsessionrc: clean X11 sessions after GNOME" "~/.xsessionrc: sessioni X11 pulite dopo GNOME"
    else
        v_warn "~/.xsessionrc without the agents-pc-setup block" "~/.xsessionrc senza il blocco di agents-pc-setup"
    fi
    # installa.sh: il nome di prima, nei pannelli applicati dalle versioni precedenti.
    # xfconfd rewrites the XML (and drops that comment) as soon as the panel saves a setting, so also
    # recognise the launchers install.sh numbers from plugin-30: they survive the rewrite.
    if grep -qsE 'agents-(pc|linux)-setup/desktop/xfce/installa?\.sh' "$xml" \
        || grep -qsF '<property name="plugin-30" type="string" value="launcher">' "$xml"; then
        v_ok "agents-pc-setup XFCE panel" "pannello XFCE di agents-pc-setup"
    elif [ -f "$HOME/.config/autostart/agents-pc-setup-pannello-xfce.desktop" ] || [ -f "$HOME/.config/autostart/agents-linux-setup-pannello-xfce.desktop" ]; then
        v_info "XFCE panel: applied at the next XFCE login" "pannello XFCE: si applica al prossimo accesso a XFCE"
    elif [ "$(scelta desktop.pannello)" = no ]; then
        v_info "XFCE panel: chosen not to change it" "pannello XFCE: scelto di non cambiarlo"
    else
        v_warn "XFCE panel not applied (desktop/xfce/install.sh from an XFCE session)" \
               "pannello XFCE non applicato (desktop/xfce/install.sh da una sessione XFCE)"
    fi
}

v_browser() {
    intestazione browser "pc" || return 0
    if [ "$ARCH" = amd64 ]; then strumento google-chrome "Google Chrome" google-chrome --version; fi
    if LC_ALL=C apt-cache policy firefox 2>/dev/null | grep -A1 '^\s*\*\*\*' | grep packages.mozilla.org >/dev/null; then
        v_ok "Firefox from the Mozilla repository: $(firefox --version 2>/dev/null)" \
             "Firefox dal repository di Mozilla: $(firefox --version 2>/dev/null)"
    elif ha snap && snap list firefox >/dev/null 2>&1; then
        if [ "$(scelta browser.firefox)" = snap ]; then v_ok "Firefox snap (chosen)" "Firefox snap (scelto)"; else v_warn "Firefox is the snap" "Firefox e' lo snap"; fi
    elif installato firefox; then
        v_ok "Firefox .deb: $(dpkg-query -W -f='${Version}' firefox)"
    else
        v_ko "Firefox not installed" "Firefox non installato"
    fi
    # Edge: before it came with the "microsoft" group of the programs
    if [ "$ARCH" = amd64 ] && [ "$(scelta_o browser.edge programmi.microsoft)" = si ]; then
        strumento microsoft-edge "Microsoft Edge" microsoft-edge --version
    fi
}

v_terminal() {
    local sess="${TMUX_SESSION:-ufficio}" p
    intestazione terminal "pc server" || return 0
    strumento tmux tmux tmux -V
    # strumenti/: il nome di prima, nei file scritti dalle versioni precedenti
    if grep -qsE 'Scritto da agents-(pc|linux)-setup/(tools|strumenti)/tmux\.sh' "$HOME/.tmux.conf"; then
        v_ok "agents-pc-setup ~/.tmux.conf" "~/.tmux.conf di agents-pc-setup"
    else
        v_ko "~/.tmux.conf is not the agents-pc-setup one" "~/.tmux.conf non e' quello di agents-pc-setup"
    fi
    for p in tpm tmux-resurrect tmux-continuum; do
        [ -d "$HOME/.tmux/plugins/$p" ] || v_ko "plugin $p missing" "manca il plugin $p"
    done
    [ -x "$HOME/.local/bin/tmux-copy-clipboard" ] && v_ok "copy to the clipboard (tmux-copy-clipboard)" "copia negli appunti (tmux-copy-clipboard)" \
        || v_ko "~/.local/bin/tmux-copy-clipboard missing" "manca ~/.local/bin/tmux-copy-clipboard"
    if [ "$(scelta terminale.autostart)" = no ]; then
        v_info "tmux automatic starts not chosen" "avvii automatici di tmux non scelti"
        return 0
    fi
    in_bashrc "tmux autostart" && v_ok "every terminal opens the $sess session" "ogni terminale apre la sessione $sess" \
        || v_warn "no tmux start in ~/.bashrc" "nessun avvio di tmux nel ~/.bashrc"
    if systemctl --user is-enabled --quiet "tmux-$sess.service" 2>/dev/null; then
        v_ok "tmux-$sess.service $(t enabled abilitato) ($(systemctl --user is-active "tmux-$sess.service" 2>/dev/null))"
    else
        v_warn "tmux-$sess.service not enabled" "tmux-$sess.service non abilitato"
    fi
    linger_attivo && v_ok "linger on: the user services start at boot" "linger attivo: i servizi dell'utente partono all'accensione" \
        || v_warn "linger off" "linger non attivo"
    if systemctl is-enabled --quiet "tmux-save-at-shutdown-$USER.service" 2>/dev/null; then
        v_ok "grid saved at shutdown" "salvataggio della griglia allo spegnimento"
    else
        v_info "no save at shutdown (it needs sudo): the one every 15 minutes remains" \
               "niente salvataggio allo spegnimento (serve sudo): resta quello ogni 15 minuti"
    fi
}

v_protections() {
    local s="$HOME/.claude/settings.json" d n
    intestazione protections "pc server" || return 0
    if swapon --show=NAME --noheadings 2>/dev/null | grep '^/dev/zram0$' >/dev/null; then
        v_ok "zram on" "zram attiva"
    else
        v_ko "zram off" "zram non attiva"
    fi
    # swap on a spinning disk: tools/system-memory.sh turns it off (unless hibernation or KEEP_DISK_SWAP=1)
    local sw src hdd="" cap ram_gb
    while IFS= read -r sw; do
        case "$sw" in /dev/zram*|"") continue ;; esac
        src="$sw"
        [ -f "$sw" ] && src="$(findmnt -no SOURCE -T "$sw" 2>/dev/null | sed 's/\[.*//')"
        if [ -b "$src" ] && lsblk -nso TYPE,ROTA "$src" 2>/dev/null | awk '$1 == "disk" && $2 == 1 {f = 1} END {exit !f}'; then
            hdd="$hdd $sw"
        fi
    done < <(swapon --show=NAME --noheadings 2>/dev/null || true)
    if [ -n "$hdd" ]; then
        v_warn "swap on HDD:$hdd (tools/system-memory.sh turns it off)" "swap su HDD:$hdd (tools/system-memory.sh la spegne)"
    fi
    if systemctl is-active --quiet earlyoom 2>/dev/null; then
        v_ok "earlyoom $(t running attivo) ($(grep -oE -- '--prefer [^ ]+' /etc/default/earlyoom 2>/dev/null | head -1 | cut -c1-40)...)"
    else
        v_ko "earlyoom not running" "earlyoom non attivo"
    fi
    [ -f /etc/sysctl.d/90-memory-pressure.conf ] && v_ok "memory sysctls (swappiness $(sysctl -n vm.swappiness))" "sysctl della memoria (swappiness $(sysctl -n vm.swappiness))" \
        || v_warn "memory sysctls not configured" "sysctl della memoria non configurati"
    if [ -f "$s" ] && jq -e '.env.CLAUDE_CODE_TOOL_MEMORY_LIMIT' "$s" >/dev/null 2>&1; then
        cap="$(jq -r '.env.CLAUDE_CODE_TOOL_MEMORY_LIMIT' "$s")"
        ram_gb=$(( ($(awk '/^MemTotal:/{print $2}' /proc/meminfo) + 1048575) / 1048576 ))
        if [[ "$cap" =~ ^([0-9]+)G$ ]] && [ "${BASH_REMATCH[1]}" -ge "$ram_gb" ]; then
            v_warn "Claude Code: cap per session $cap, not below the RAM (${ram_gb} GB): it never triggers (tools/agent-memory.sh)" \
                   "Claude Code: tetto per sessione $cap, non sotto la RAM (${ram_gb} GB): non scatta mai (tools/agent-memory.sh)"
        else
            v_ok "Claude Code: $(t "cap per session" "tetto per sessione") $cap"
        fi
    elif [ "$(scelta protezioni.agenti)" = no ]; then
        v_info "memory defenses for the agents not chosen" "difese di memoria per gli agent non scelte"
    else
        v_ko "Claude Code: no memory cap per session" "Claude Code: nessun tetto di memoria per sessione"
    fi
    if [ -f "$s" ] && jq -e --arg h "$HOME/.claude/hooks/memguard.sh" '[.hooks.PreToolUse[]?.hooks[]? | select(.command == $h)] | length > 0' "$s" >/dev/null 2>&1; then
        v_ok "memguard hook registered" "hook memguard registrato"
    elif [ "$(scelta protezioni.agenti)" != no ]; then
        v_ko "memguard hook not registered" "hook memguard non registrato"
    fi
    if [ -f "$HOME/.claude/hooks/private-dirs.py" ]; then
        n="$(sed 's/#.*//; /^[[:space:]]*$/d' "$HOME/.claude/private-dirs.txt" 2>/dev/null | wc -l)"
        v_ok "private folders: $n in the list" "cartelle private: $n nell'elenco"
    else
        v_info "private folders not active (optional)" "cartelle private non attive (facoltative)"
    fi
    for d in /sys/bus/pci/devices/*; do
        if [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] && [[ "$(cat "$d/class" 2>/dev/null)" == 0x03* ]]; then
            if nvidia-smi >/dev/null 2>&1; then
                v_ok "NVIDIA driver active" "driver NVIDIA attivo"
            else
                v_ko "NVIDIA card without an active driver (sudo ubuntu-drivers install)" \
                     "scheda NVIDIA senza driver attivo (sudo ubuntu-drivers install)"
            fi
            break
        fi
    done
}

v_remote_access() {
    local dropin=/etc/ssh/sshd_config.d/05-agents-pc-setup.conf c n
    # PCs set up before have it with the old name, until the next setup renames it
    [ -f "$dropin" ] || [ ! -f /etc/ssh/sshd_config.d/05-agents-linux-setup.conf ] || dropin=/etc/ssh/sshd_config.d/05-agents-linux-setup.conf
    local pcs="${XDG_CONFIG_HOME:-$HOME/.config}/remote-pcs"
    intestazione remote-access "pc server" || return 0
    if installato openssh-server; then
        if systemctl is-active --quiet ssh || systemctl is-active --quiet ssh.socket; then
            v_ok "ssh server running" "server ssh attivo"
        else
            v_ko "ssh server not running" "server ssh non attivo"
        fi
        if [ -f "$dropin" ]; then
            v_ok "ssh: key login only" "ssh: solo accesso a chiave"
        elif [ -s "$HOME/.ssh/authorized_keys" ]; then
            v_warn "ssh: still accepts passwords (./setup.sh --section remote-access)" \
                   "ssh: accetta ancora le password (./setup.sh --section remote-access)"
        else
            v_warn "ssh: no key in ~/.ssh/authorized_keys, password login" \
                   "ssh: nessuna chiave in ~/.ssh/authorized_keys, accesso con password"
        fi
    else
        v_info "ssh server not installed" "server ssh non installato"
    fi
    # the client is the way OUT: off at boot, a Remote PCs icon turns it on (twingate start)
    if ha twingate; then
        if [ "$(twingate status 2>/dev/null)" = online ]; then
            v_ok "Twingate connected" "Twingate collegato"
        elif ! grep -qs . /etc/twingate/network.conf; then
            v_warn "Twingate: network not set up (./login.sh twingate)" "Twingate: rete non configurata (./login.sh twingate)"
        elif [ "$(cat /etc/twingate/autostart.conf 2>/dev/null)" = 1 ]; then
            v_warn "Twingate client connects at boot, it is only needed to reach the other PCs (./setup.sh --section remote-access)" \
                   "il client Twingate si collega all'avvio, serve solo per raggiungere gli altri PC (./setup.sh --section remote-access)"
        else
            v_ok "Twingate client ready: it connects when you open a remote PC" \
                 "client Twingate pronto: si collega quando apri un PC remoto"
        fi
    else
        v_info "Twingate client not installed" "client Twingate non installato"
    fi
    # grep senza -q: con pipefail, un grep che esce prima farebbe fallire tailscale (SIGPIPE)
    if ha tailscale; then
        if tailscale status --json 2>/dev/null | grep '"BackendState": *"Running"' >/dev/null; then
            v_ok "Tailscale connected" "Tailscale collegato"
        elif [ "$(scelta accesso.tailscale-raggiungibile)" = no ] \
            && tailscale status --json 2>/dev/null | grep '"BackendState": *"Stopped"' >/dev/null; then
            v_ok "Tailscale logged in, off until you open a remote PC" "Tailscale con l'accesso fatto, spento finche' non apri un PC remoto"
        else
            v_warn "Tailscale: not connected (./login.sh tailscale)" "Tailscale: non collegato (./login.sh tailscale)"
        fi
    elif [ "$(scelta accesso.tailscale)" = si ]; then
        v_info "Tailscale client not installed" "client Tailscale non installato"
    fi
    if [ "$(scelta accesso.protezioni)" = si ] || [ -f /etc/sysctl.d/90-panic-reboot.conf ]; then
        if bash "$QUI/tools/remote-protections.sh" --check >/dev/null 2>&1; then
            v_ok "remote access protections (memory, kernel crashes)" "protezioni dell'accesso remoto (memoria, crash del kernel)"
        else
            v_warn "remote access protections incomplete: $QUI/tools/remote-protections.sh --check" \
                   "protezioni dell'accesso remoto incomplete: $QUI/tools/remote-protections.sh --check"
        fi
    fi
    # the connector is the way IN: Docker must start at boot. "docker ps" only when Docker is up or
    # starts at boot, so as not to wake a Docker that starts on demand.
    if { systemctl is-active --quiet docker 2>/dev/null || systemctl is-enabled --quiet docker.service 2>/dev/null; } \
        && docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        c="$(docker ps -a --format '{{.Names}} {{.Status}}' | grep '^twingate-' | head -1)"
        v_ok "Twingate connector: $c" "connector Twingate: $c"
        systemctl is-enabled --quiet docker.service 2>/dev/null \
            || v_warn "Docker does not start at boot: the connector stays off after a reboot (sudo systemctl enable docker)" \
                      "Docker non parte all'avvio: dopo un riavvio il connector resta spento (sudo systemctl enable docker)"
        systemctl --user is-enabled --quiet twingate-connector-watchdog.timer 2>/dev/null \
            && v_ok "connector checked every 5 minutes" "connector controllato ogni 5 minuti" \
            || v_warn "connector check not installed (twingate-connector install-watchdog)" \
                      "controllo del connector non installato (twingate-connector install-watchdog)"
    elif [ "$(scelta accesso.connector)" = si ]; then
        v_warn "Twingate connector chosen but not created (./login.sh twingate)" \
               "connector Twingate scelto ma non creato (./login.sh twingate)"
    fi
    if [ "$RUOLO" = pc ] && [ "$(scelta accesso.remote-pcs)" = si ]; then
        if [ -x "$HOME/.local/bin/remote-pcs" ]; then
            n="$(find "$pcs" -maxdepth 1 -type f -name '*.conf' 2>/dev/null | wc -l)"
            v_ok "remote PCs icons (remote-pcs): $n PCs" "icone dei PC remoti (remote-pcs): $n PC"
        else
            v_warn "remote PCs icons: remote-pcs not installed (./setup.sh --section remote-access)" \
                   "icone dei PC remoti: remote-pcs non installato (./setup.sh --section remote-access)"
        fi
    fi
}

v_agents() {
    local s="$HOME/.claude/settings.json" r v
    intestazione agents "pc server" || return 0
    # each agent only if chosen: zero, one or more of them
    for r in claude:Claude\ Code codex:Codex agy:agy\ \(Antigravity\); do
        if [ "$(scelta "agenti.${r%%:*}")" = no ] && ! ha "${r%%:*}"; then
            v_info "${r#*:}: chosen not to install it" "${r#*:}: scelto di non installarlo"
        else
            strumento "${r%%:*}" "${r#*:}" "${r%%:*}" --version
        fi
    done
    if ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; then
        v_ok "Copilot CLI: $(copilot --version 2>/dev/null | head -1)"
    elif [ "$(scelta agenti.copilot)" = no ]; then
        v_info "Copilot CLI: chosen not to install it" "Copilot CLI: scelto di non installarlo"
    else
        v_ko "Copilot CLI: not found (npm install -g @github/copilot)" "Copilot CLI: non trovato (npm install -g @github/copilot)"
    fi
    if [[ "$(command -v node 2>/dev/null)" == "$HOME/.nvm/"* ]]; then
        v_ok "Node $(node -v) (nvm)"
    else
        v_warn "Node does not come from nvm: $(command -v node || echo missing)" \
               "Node non arriva da nvm: $(command -v node || echo assente)"
    fi
    if [ "$(jq -r '.cleanupPeriodDays // empty' "$s" 2>/dev/null)" = 73000 ]; then
        v_ok "Claude Code: chats never deleted" "Claude Code: chat mai cancellate"
    elif [ "$(scelta agenti.impostazioni-claude)" != no ]; then
        v_ko "Claude Code: chats deleted after 30 days (cleanupPeriodDays)" "Claude Code: chat cancellate dopo 30 giorni (cleanupPeriodDays)"
    fi
    if [ "$(scelta agenti.personali)" = si ]; then
        for r in "${STRUMENTI_PERSONALI[@]}"; do
            # each tool has its own choice (agenti.personali.<item>); PCs set up before: the group's "si"
            case "$r" in
                agents-telegram-discord-bridge) v=bridge ;; agents-account-switcher) v=claude-account ;;
                agents-chat-search) v=chat-search ;; agents-codex-autoresume) v=codex-autoresume ;;
                agents-chat-port) v=chat-port ;; *) v="" ;;
            esac
            if [ -n "$v" ] && [ -z "${PERSONAL_TOOLS:-}" ] && [ "$(scelta_o "agenti.personali.$v" agenti.personali)" != si ]; then
                continue
            fi
            if [ -d "$CARTELLA_CODICE/$r/.git" ]; then
                v_ok "$r $(t in in) $CARTELLA_CODICE"
            else
                v_ko "$r not cloned (./setup.sh --section agents)" "$r non clonato (./setup.sh --section agents)"
            fi
        done
    fi
}

# voce GROUP ITEM OLD_KEY — 0 if ITEM of GROUP is chosen: its own key (programmi.GROUP.ITEM), or else
# the old group (OLD_KEY) for PCs set up before the lists
voce() { [ "$(scelta_o "programmi.$1.$2" "$3")" = si ]; }

v_programs() {
    local cloud db
    intestazione programs "pc server" || return 0
    if [[ "$(command -v node 2>/dev/null)" == "$HOME/.nvm/"* ]] || ha node; then
        strumento pnpm "pnpm (corepack)" pnpm --version
    fi
    if [ "$(scelta programmi.sviluppo)" = si ]; then
        if voce sviluppo docker programmi.sviluppo; then
            strumento docker Docker docker --version
            id -nG "$USER" | grep -w docker >/dev/null && v_ok "$USER in the docker group" "$USER nel gruppo docker" \
                || v_warn "$USER is not in the docker group (or a new login is needed)" "$USER non e' nel gruppo docker (o serve un nuovo accesso)"
        fi
        voce sviluppo python programmi.sviluppo && strumento pipx pipx pipx --version
        [ "$RUOLO" = pc ] && voce sviluppo vscode programmi.sviluppo && strumento code "VS Code" code --version
    else
        v_info "development tools not chosen" "strumenti di sviluppo non scelti"
    fi
    # PostgreSQL: before the lists psql was in "sviluppo" and pgAdmin in "microsoft"
    db="$(scelta programmi.database)"
    if [ -z "$db" ]; then
        if [ "$(scelta programmi.sviluppo)" = si ] || [ "$(scelta programmi.microsoft)" = si ]; then db=si; fi
    fi
    if [ "$db" = si ]; then
        voce database psql programmi.sviluppo && strumento psql "$(t "PostgreSQL client" "client PostgreSQL")" psql --version
        if [ "$RUOLO" = pc ] && voce database pgadmin programmi.microsoft; then
            installato pgadmin4-desktop && v_ok "pgAdmin" || v_ko "pgAdmin not installed" "pgAdmin non installato"
        fi
    fi
    cloud="$(scelta_o programmi.cloud programmi.microsoft)"
    if [ "$cloud" = si ]; then
        voce cloud az programmi.microsoft && strumento az "Azure CLI" az version --query '"azure-cli"' -o tsv
        voce cloud func programmi.microsoft && strumento func "Azure Functions Core Tools" func --version
        voce cloud kubectl programmi.microsoft && strumento kubectl kubectl kubectl version --client
    fi
    [ "$RUOLO" = pc ] || return 0
    if [ "$(scelta programmi.ufficio)" = si ]; then
        case "$(scelta programmi.ufficio.suite)" in
            libreoffice) strumento libreoffice LibreOffice libreoffice --version ;;
            onlyoffice) flatpak info org.onlyoffice.desktopeditors >/dev/null 2>&1 && v_ok "OnlyOffice (Flathub)" \
                            || v_ko "OnlyOffice not installed" "OnlyOffice non installato" ;;
        esac
        voce ufficio vlc programmi.ufficio && strumento vlc VLC vlc --version
        voce ufficio copyq programmi.ufficio && strumento copyq CopyQ copyq --version
        voce ufficio timeshift programmi.ufficio && strumento timeshift Timeshift timeshift --version
    fi
    if [ "$(scelta programmi.discord)" = si ]; then
        { flatpak info com.discordapp.Discord >/dev/null 2>&1 || installato discord; } && v_ok "Discord" \
            || v_ko "Discord not installed" "Discord non installato"
    fi
    case "$(scelta programmi.api)" in
        bruno) flatpak info com.usebruno.Bruno >/dev/null 2>&1 && v_ok "Bruno (Flathub)" || v_ko "Bruno not installed" "Bruno non installato" ;;
        postman) flatpak info com.getpostman.Postman >/dev/null 2>&1 && v_ok "Postman (Flathub)" || v_ko "Postman not installed" "Postman non installato" ;;
    esac
    return 0
}

v_remote_desktop() {
    local conf="${XDG_CONFIG_HOME:-$HOME/.config}"
    intestazione remote-desktop "server" || return 0
    if [ -z "$(scelta_sezione remote-desktop)" ]; then
        v_info "remote desktop not installed (optional: ./setup.sh --section remote-desktop)" \
               "desktop remoto non installato (facoltativo: ./setup.sh --section remote-desktop)"
        return 0
    fi
    ha Xvnc && v_ok "TigerVNC (Xvnc)" || v_ko "Xvnc not installed" "Xvnc non installato"
    ha xvfb-run && v_ok "xvfb-run (browser without a screen)" "xvfb-run (browser senza schermo)" \
        || v_ko "xvfb-run not installed" "xvfb-run non installato"
    if ha remote-desktop; then
        v_ok "$(t "remote-desktop command" "comando remote-desktop") ($(remote-desktop status 2>/dev/null | head -1))"
    else
        v_ko "remote-desktop command not installed" "comando remote-desktop non installato"
    fi
    [ -f "$HOME/.claude/skills/remote-desktop/SKILL.md" ] && v_ok "remote-desktop skill for Claude Code" "skill remote-desktop per Claude Code" \
        || v_ko "remote-desktop skill not installed" "skill remote-desktop non installata"
    # ~/.config/desktop-remoto: la cartella delle versioni precedenti
    { [ -s "$conf/remote-desktop/passwd" ] || [ -s "$conf/desktop-remoto/passwd" ]; } \
        && v_ok "VNC password chosen" "password VNC scelta" \
        || v_warn "VNC password not chosen (remote-desktop password)" "password VNC non scelta (remote-desktop password)"
}

v_logins() {
    titolo "Logins" "Accessi"
    bash "$QUI/login.sh" --list | tail -n +2
}

# ---------- via ----------
SCELTE_SEZ=("$@")
for a in "$@"; do
    case "$a" in
        -h|--help) uso; exit 0 ;;
        *) [[ " ${TUTTE[*]} " == *" $a "* ]] || muori "Unknown section: $a (${TUTTE[*]})" "Sezione sconosciuta: $a (${TUTTE[*]})" ;;
    esac
done
[ ${#SCELTE_SEZ[@]} -gt 0 ] || SCELTE_SEZ=("${TUTTE[@]}")

rileva_distro
RUOLO="$(scelta ruolo)"
# Node, npm e quello che c'e' dentro (codex, copilot, pnpm) stanno nel PATH di nvm
carica_nvm >/dev/null 2>&1 || true
echo "🔍 $(t "agents-pc-setup check (read only)" "Verifica di agents-pc-setup (solo lettura)")"
v_sistema
for s in "${SCELTE_SEZ[@]}"; do
    "v_${s//-/_}"
done
echo
echo "------------------------------------------------"
echo "🏁 $(t "Check done" "Verifica finita"): ✅ $N_OK   ⚠️ $N_AVVISI   ❌ $N_KO"
[ "$N_KO" -eq 0 ]
