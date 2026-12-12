#!/bin/bash
# 09-remote-desktop.sh — (server) desktop leggero su VNC, SPENTO finche' non serve: XFCE minimo, Google
# Chrome, TigerVNC (Xvnc solo su 127.0.0.1, ci si arriva con un tunnel ssh attraverso Twingate) e xvfb
# per i test con il browser senza schermo. Il comando remote-desktop on|off|status|password va in
# ~/.local/bin e gira come servizio utente, senza sudo; la skill remote-desktop spiega agli agent
# (Claude Code, Codex) quando accenderlo e di spegnerlo dopo. Il comando e la skill con il vecchio nome
# (desktop-remoto) si tolgono dopo aver installato i nuovi.
# Dal pc ci si collega con Remmina (sezione remote-access).
# Da sola: ./sections/09-remote-desktop.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PACCHETTI_DESKTOP_REMOTO=(tigervnc-standalone-server tigervnc-tools xvfb xauth dbus-x11 xfce4-session xfwm4
    xfce4-panel xfdesktop4 xfce4-settings xfce4-terminal thunar adwaita-icon-theme fonts-dejavu-core)

# senza i pacchetti "consigliati": su un server non serve tirarsi dietro un desktop completo
installa_minimo() {
    local p mancanti=()
    [ "$SUDO_OK" = 1 ] && apt_update
    for p in "$@"; do
        installato "$p" && continue
        if [ "$SUDO_OK" = 1 ] && ! esiste_pacchetto "$p"; then
            info "$p is not available on this release: skipping." "$p non c'e' su questa versione: salto."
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
    local sorgente="$LINUX_SETUP_DIR/skills/remote-desktop/SKILL.md" d
    for d in "$HOME/.claude" "$HOME/.codex"; do
        # la cartella di Claude si crea comunque; quella di Codex solo se Codex c'e' gia'
        [ "$d" = "$HOME/.codex" ] && [ ! -d "$d" ] && continue
        if [ "$(copia_se_diverso "$sorgente" "$d/skills/remote-desktop/SKILL.md" 0644)" = cambiato ]; then
            ok "remote-desktop skill in $d/skills/remote-desktop/" "Skill remote-desktop in $d/skills/remote-desktop/"
        fi
        if [ -d "$d/skills/desktop-remoto" ]; then rm -rf "$d/skills/desktop-remoto"; info "Removed the old skill $d/skills/desktop-remoto" "Tolta la vecchia skill $d/skills/desktop-remoto"; fi
    done
}

sezione_remote_desktop() {
    installa_minimo "${PACCHETTI_DESKTOP_REMOTO[@]}"
    if [ "$ARCH" = amd64 ]; then
        info "Google Chrome in the remote desktop: for tests with the browser and the Claude in Chrome extension." \
             "Google Chrome nel desktop remoto: per le prove con il browser e l'estensione Claude in Chrome."
        # la chiave della scelta resta quella di prima (desktop-remoto.chrome): e' interna
        if chiedi_sn desktop-remoto.chrome "Install Google Chrome?" "Installare Google Chrome?" S; then
            # stessa funzione della sezione browser
            # shellcheck source=03-browser.sh
            . "$LINUX_SETUP_DIR/sections/03-browser.sh"
            installa_chrome
        fi
    fi
    if [ "$(copia_se_diverso "$LINUX_SETUP_DIR/tools/remote-desktop" "$HOME/.local/bin/remote-desktop" 0755)" = cambiato ]; then
        ok "~/.local/bin/remote-desktop installed" "~/.local/bin/remote-desktop installato"
    fi
    if [ -e "$HOME/.local/bin/desktop-remoto" ] || [ -L "$HOME/.local/bin/desktop-remoto" ]; then rm -f "$HOME/.local/bin/desktop-remoto"; info "Removed the old command ~/.local/bin/desktop-remoto (now remote-desktop)" "Tolto il vecchio comando ~/.local/bin/desktop-remoto (ora remote-desktop)"; fi
    installa_skill
    if [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != yes ]; then
        loginctl enable-linger "$USER" 2>/dev/null || { [ "$SUDO_OK" = 1 ] && sudo loginctl enable-linger "$USER"; } \
            || per_admin "sudo loginctl enable-linger $USER"
    fi
    # anche la password nella cartella di prima (desktop-remoto) vale
    [ -s "${XDG_CONFIG_HOME:-$HOME/.config}/remote-desktop/passwd" ] || [ -s "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-remoto/passwd" ] \
        || da_fare "Remote desktop: choose the password with remote-desktop password (then remote-desktop on when needed)" \
                   "Desktop remoto: scegli la password con remote-desktop password (poi remote-desktop on quando serve)"
    annota "✅ remote-desktop: ready and off (remote-desktop on|off|status)" "✅ remote-desktop: pronto e spento (remote-desktop on|off|status)"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_remote_desktop "$@"
fi
