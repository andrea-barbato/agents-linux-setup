#!/bin/bash
# 01-base.sh — aggiornamenti di sistema, strumenti di base, snap tolto del tutto (se lo vuoi), GitHub CLI
# dal repository ufficiale e, sulle LTS, il kernel HWE (piu' recente, per l'hardware nuovo) se lo vuoi.
# Snap: le app con un repository apt ufficiale vengono da apt, le altre da Flathub. Prima di toglierlo
# Firefox passa al deb di Mozilla (con il suo profilo); un blocco in apt impedisce che torni.
# Senza sudo: gh dalla release ufficiale in ~/.local/bin (checksum verificato), il resto all'admin.
# Da sola: ./sections/01-base.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PACCHETTI_BASE=(git curl wget ca-certificates gnupg jq rsync zip unzip tree build-essential tmux btop
    openssh-client python3)

# gh nella home dalla release ufficiale di GitHub, con il controllo del checksum (come config_ai_shed)
gh_nella_home() {
    local ver arch d a
    case "$ARCH" in amd64|arm64) arch="$ARCH" ;; *) avviso "gh: architecture $ARCH not supported" "gh: architettura $ARCH non prevista"; return 0 ;; esac
    # niente "| head" con pipefail: chiudendo prima del tempo farebbe fallire chi scrive
    ver="$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')"
    ver="${ver%%$'\n'*}"
    [ -n "$ver" ] || { avviso "gh: cannot find the latest version" "gh: non trovo l'ultima versione"; return 0; }
    if ha gh && gh --version | grep "gh version $ver " >/dev/null; then
        ok "gh $ver already installed" "gh $ver gia' presente"
        return 0
    fi
    a="gh_${ver}_linux_${arch}"
    d="$(mktemp -d)"
    passo "gh $ver in ~/.local/bin (official release)" "gh $ver in ~/.local/bin (release ufficiale)"
    curl -fsSL -o "$d/$a.tar.gz" "https://github.com/cli/cli/releases/download/v$ver/$a.tar.gz"
    curl -fsSL -o "$d/sums.txt" "https://github.com/cli/cli/releases/download/v$ver/gh_${ver}_checksums.txt"
    (cd "$d" && grep " $a.tar.gz\$" sums.txt | sha256sum -c - >/dev/null) || { rm -rf "$d"; muori "gh checksum not valid" "checksum di gh non valido"; }
    tar -C "$d" -xzf "$d/$a.tar.gz"
    install -m 0755 "$d/$a/bin/gh" "$HOME/.local/bin/gh"
    rm -rf "$d"
    ok "gh $ver in ~/.local/bin"
}

gh_ufficiale() {
    if [ "$SUDO_OK" != 1 ]; then
        ha gh && [[ "$(command -v gh)" != "$HOME/.local/bin/gh" ]] && { ok "gh: $(gh --version | head -1)"; return 0; }
        gh_nella_home
        return 0
    fi
    # https://github.com/cli/cli/blob/trunk/docs/install_linux.md — quello di Ubuntu e' vecchio
    aggiungi_repo githubcli https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        https://cli.github.com/packages stable main "$ARCH"
    # anche se c'e' gia' quello di Ubuntu: apt lo porta alla versione del repository di GitHub
    apt_update
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q gh
    ok "gh: $(gh --version | head -1)"
}

kernel_hwe() {
    local meta="linux-generic-hwe-$BASE_VERSIONE" k
    [ "$BASE_LTS" = 1 ] || return 0
    [ "$SUDO_OK" = 1 ] || return 0
    if installato "$meta"; then
        ok "HWE kernel already installed ($meta)" "Kernel HWE gia' installato ($meta)"
        return 0
    fi
    if ! esiste_pacchetto "$meta"; then
        k="$(uname -r)"
        info "No HWE kernel for $BASE_VERSIONE (yet): keeping the standard one, $k." \
             "Nessun kernel HWE per la $BASE_VERSIONE (per ora): resta quello di serie, $k."
        return 0
    fi
    info "HWE kernel: a newer kernel version, supported by Ubuntu, useful with new hardware." \
         "Kernel HWE: versione piu' recente del kernel, supportata da Ubuntu, utile con hardware nuovo."
    if chiedi_sn base.hwe "Install the HWE kernel ($meta)?" "Installare il kernel HWE ($meta)?" N; then
        installa_pacchetti "$meta"
        da_fare "Reboot to use the HWE kernel" "Riavvia per usare il kernel HWE"
    fi
}

NOSNAP=/etc/apt/preferences.d/nosnap.pref
# gli snap che Ubuntu, Xubuntu e Ubuntu Server mettono da soli: toglierli non perde niente di tuo
SNAP_DI_SERIE='^(bare|core[0-9]*|snapd|snapd-desktop-integration|snap-store|firmware-updater|desktop-security-center|prompting-client|gtk-common-themes|gnome-[0-9]+-[0-9]+|mesa-[0-9]+|kf[0-9]+-core[0-9]+|firefox)$'
# pacchetti apt che se ne vanno con snapd senza fare danni (quelli di transizione verso gli snap)
APT_CON_SNAPD='snapd|firefox|thunderbird|chromium-browser|gnome-software-plugin-snap|lxd-installer|snapd-xdg-open'

togli_snap() {
    local s altri=() def=S rimossi inattesi i
    if ! ha snap && ! installato snapd; then
        if [ -f "$NOSNAP" ]; then ok "No snap (blocked in apt)" "Niente snap (bloccato in apt)"; else ok "No snap" "Niente snap"; fi
        return 0
    fi
    if [ "$SUDO_OK" != 1 ]; then
        info "snap is installed: only the admin can remove it." "snap e' installato: puo' toglierlo solo l'admin."
        return 0
    fi
    for s in $(snap list 2>/dev/null | awk 'NR > 1 {print $1}'); do
        [[ "$s" =~ $SNAP_DI_SERIE ]] || altri+=("$s")
    done
    info "snap: Ubuntu's own app format. Without it apps come from apt or Flathub, start faster and update.sh updates them; Firefox moves to the Mozilla .deb, with its profile." \
         "snap: il formato di app di Ubuntu. Senza, le app vengono da apt o Flathub, partono prima e le aggiorna update.sh; Firefox passa al .deb di Mozilla, con il suo profilo."
    if [ ${#altri[@]} -gt 0 ]; then
        avviso "These snaps would go too: ${altri[*]} (reinstall them from apt or Flathub; their data stays in ~/snap)." \
               "Andrebbero via anche questi snap: ${altri[*]} (reinstallali da apt o Flathub; i loro dati restano in ~/snap)."
        def=N
    fi
    chiedi_sn base.snap "Remove snap completely?" "Togliere snap del tutto?" "$def" || return 0
    # prima di toccare qualcosa: cosa toglierebbe apt insieme a snapd?
    rimossi=snapd
    if installato snapd; then
        rimossi="$(LC_ALL=C apt-get -s purge snapd 2>/dev/null | awk '/^Purg /{print $2}' | paste -sd' ' || true)"
        inattesi="$(tr ' ' '\n' <<< "$rimossi" | grep -vxE "$APT_CON_SNAPD" | paste -sd' ' || true)"
        if [ -n "$inattesi" ]; then
            avviso "With snapd apt would also remove: $inattesi" "Con snapd apt toglierebbe anche: $inattesi"
            conferma "Remove them too?" "Toglierli lo stesso?" N || { info "snap stays." "snap resta."; return 0; }
        fi
    fi

    # Firefox: il deb di Mozilla prende il posto dello snap e il profilo viene copiato
    if firefox_snap; then firefox_mozilla; fi
    if [ -d "$HOME/snap/thunderbird/common/.thunderbird" ] && [ ! -d "$HOME/.thunderbird" ]; then
        cp -a "$HOME/snap/thunderbird/common/.thunderbird" "$HOME/"
        ok "Thunderbird profile copied to ~/.thunderbird" "Profilo di Thunderbird copiato in ~/.thunderbird"
    fi

    passo "Removing the snaps" "Tolgo gli snap"
    # prima le app, poi quelli da cui dipendono (gnome-*, core*, bare): a ogni giro se ne toglie qualcuno
    for i in 1 2 3 4 5; do
        mapfile -t altri < <(snap list 2>/dev/null | awk 'NR > 1 && $1 != "snapd" {print $1}')
        [ ${#altri[@]} -eq 0 ] && break
        [ "$i" = 5 ] && { info "Still there, apt removes them with snapd: ${altri[*]}" "Ancora presenti, li toglie apt con snapd: ${altri[*]}"; break; }
        for s in "${altri[@]}"; do sudo snap remove --purge "$s" >/dev/null 2>&1 || true; done
    done

    if installato snapd; then
        sudo systemctl stop snapd.socket snapd.service >/dev/null 2>&1 || true
        passo "apt purge snapd ($rimossi)"
        sudo env DEBIAN_FRONTEND=noninteractive apt-get purge -y -q snapd
    fi
    sudo rm -rf /snap /var/snap /var/lib/snapd /var/cache/snapd

    # come Linux Mint: apt non lo reinstalla piu', neanche come dipendenza
    printf 'Package: snapd\nPin: release a=*\nPin-Priority: -10\n' > "$STATO_DIR/nosnap"
    cmp -s "$STATO_DIR/nosnap" "$NOSNAP" || sudo install -m 0644 "$STATO_DIR/nosnap" "$NOSNAP"
    ok "snap removed and blocked in apt ($NOSNAP)" "snap tolto e bloccato in apt ($NOSNAP)"
    if [ -d "$HOME/snap" ]; then
        info "~/snap stays (old data of the snaps): delete it when you no longer need it: rm -rf ~/snap" \
             "~/snap resta (vecchi dati degli snap): cancellala quando non ti serve piu': rm -rf ~/snap"
    fi
    annota "✅ base: snap removed and blocked in apt" "✅ base: snap tolto e bloccato in apt"
}

sezione_base() {
    local v
    assicura_local_bin_nel_path
    if [ "$SUDO_OK" = 1 ]; then
        passo "System update (stays on the same release)" "Aggiornamento del sistema (resta sulla stessa versione)"
        apt_update
        sudo env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q \
            -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
    else
        per_admin "sudo apt update && sudo apt full-upgrade -y"
    fi
    local pacchetti=("${PACCHETTI_BASE[@]}")
    [ "$RUOLO" = pc ] && pacchetti+=(xclip)
    installa_pacchetti "${pacchetti[@]}"
    togli_snap
    gh_ufficiale
    kernel_hwe
    v="$(gh --version 2>/dev/null | head -1 | awk '{print $3}')" || true
    annota "✅ base: $([ "$SUDO_OK" = 1 ] && echo 'system updated, ')basic tools, gh $v" \
           "✅ base: $([ "$SUDO_OK" = 1 ] && echo 'sistema aggiornato, ')strumenti di base, gh $v"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_base "$@"
fi
