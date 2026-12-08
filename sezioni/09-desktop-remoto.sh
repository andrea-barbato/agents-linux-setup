#!/bin/bash
# 09-desktop-remoto.sh — (server) desktop leggero su VNC, SPENTO finche' non serve: XFCE minimo, Google
# Chrome, TigerVNC (Xvnc solo su 127.0.0.1, ci si arriva con un tunnel ssh attraverso Twingate) e xvfb
# per i test con il browser senza schermo. Il comando desktop-remoto on|off|stato|password va in
# ~/.local/bin e gira come servizio utente, senza sudo; la skill desktop-remoto spiega agli agent
# (Claude Code, Codex) quando accenderlo e di spegnerlo dopo.
# Dal pc ci si collega con Remmina (sezione accesso-remoto).
# Da sola: ./sezioni/09-desktop-remoto.sh [--chiedi] [--predefinite] [--senza-sudo] [--ruolo pc|server]

# shellcheck source=../lib/comune.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/comune.sh"

PACCHETTI_DESKTOP_REMOTO=(tigervnc-standalone-server tigervnc-tools xvfb xauth dbus-x11 xfce4-session xfwm4
    xfce4-panel xfdesktop4 xfce4-settings xfce4-terminal thunar adwaita-icon-theme fonts-dejavu-core)

# senza i pacchetti "consigliati": su un server non serve tirarsi dietro un desktop completo
installa_minimo() {
    local p mancanti=()
    [ "$SUDO_OK" = 1 ] && apt_update
    for p in "$@"; do
        installato "$p" && continue
        if [ "$SUDO_OK" = 1 ] && ! esiste_pacchetto "$p"; then
            info "$p non c'e' su questa versione: salto."
            continue
        fi
        mancanti+=("$p")
    done
    [ ${#mancanti[@]} -eq 0 ] && return 0
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo apt install -y --no-install-recommends ${mancanti[*]}"
        return 0
    fi
    passo "apt install --no-install-recommends ${mancanti[*]}"
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${mancanti[@]}"
}

installa_skill() {
    local sorgente="$LINUX_SETUP_DIR/skills/desktop-remoto/SKILL.md" d
    for d in "$HOME/.claude" "$HOME/.codex"; do
        # la cartella di Claude si crea comunque; quella di Codex solo se Codex c'e' gia'
        [ "$d" = "$HOME/.codex" ] && [ ! -d "$d" ] && continue
        if [ "$(copia_se_diverso "$sorgente" "$d/skills/desktop-remoto/SKILL.md" 0644)" = cambiato ]; then
            ok "Skill desktop-remoto in $d/skills/desktop-remoto/"
        fi
    done
}

sezione_desktop_remoto() {
    installa_minimo "${PACCHETTI_DESKTOP_REMOTO[@]}"
    if [ "$ARCH" = amd64 ]; then
        info "Google Chrome nel desktop remoto: per le prove con il browser e l'estensione Claude in Chrome."
        if chiedi_sn desktop-remoto.chrome "Installare Google Chrome?" S; then
            # stessa funzione della sezione browser
            # shellcheck source=03-browser.sh
            . "$LINUX_SETUP_DIR/sezioni/03-browser.sh"
            installa_chrome
        fi
    fi
    if [ "$(copia_se_diverso "$LINUX_SETUP_DIR/strumenti/desktop-remoto" "$HOME/.local/bin/desktop-remoto" 0755)" = cambiato ]; then
        ok "~/.local/bin/desktop-remoto installato"
    fi
    installa_skill
    if [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != yes ]; then
        loginctl enable-linger "$USER" 2>/dev/null || { [ "$SUDO_OK" = 1 ] && sudo loginctl enable-linger "$USER"; } \
            || per_admin "sudo loginctl enable-linger $USER"
    fi
    [ -s "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-remoto/passwd" ] \
        || da_fare "Desktop remoto: scegli la password con desktop-remoto password (poi desktop-remoto on quando serve)"
    annota "✅ desktop-remoto: pronto e spento (desktop-remoto on|off|stato)"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_desktop_remoto "$@"
fi
