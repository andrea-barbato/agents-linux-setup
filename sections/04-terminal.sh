#!/bin/bash
# 04-terminal.sh — tmux con mouse, copia negli appunti, intestazione dei pannelli, salvataggio e
# ripristino (tools/tmux.sh, guida in docs/tmux.md). Una domanda sola, salvata: gli avvii automatici
# (ogni terminale apre la sessione, sessione all'accensione, terminale all'accesso grafico).
# Senza sudo va lo stesso: manca solo il salvataggio allo spegnimento (servizio di sistema).
# Da sola: ./sections/04-terminal.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

sezione_terminal() {
    local modo=--no-autostart auto=no sess="${TMUX_SESSION:-ufficio}"
    installa_pacchetti tmux git python3
    if ! ha tmux; then
        avviso "tmux is not there yet (the admin installs it): run the section again afterwards." \
               "tmux non c'e' ancora (lo installa l'admin): rilancia la sezione dopo."
        return 0
    fi
    info "Autostarts: every terminal (ssh too) opens the tmux session \"$sess\", which starts" \
         "Avvii automatici: ogni terminale (anche ssh) apre la sessione tmux \"$sess\", che parte"
    info "at boot and restarts if it dies; on the pc the terminal opens already attached at graphical login." \
         "all'accensione e riparte se cade; sul pc il terminale si apre gia' collegato all'accesso grafico."
    # the session at boot is for the PC that works (remoto); a postazione only needs the configuration
    if chiedi_sn terminale.autostart "Install the tmux autostarts?" "Installare gli avvii automatici di tmux?" "$(profilo_remoto && echo S || echo N)"; then
        modo=--autostart
        auto=si
    fi
    SUDO_OK="$SUDO_OK" bash "$LINUX_SETUP_DIR/tools/tmux.sh" "$modo"
    annota "✅ terminal: tmux configured, autostarts $(si_no "$auto") (guide: docs/tmux.md)" \
           "✅ terminale: tmux configurato, avvii automatici $(si_no "$auto") (guida: docs/tmux.md)"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_terminal "$@"
fi
