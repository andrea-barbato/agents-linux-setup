#!/bin/bash
# 04-terminale.sh — tmux con mouse, copia negli appunti, intestazione dei pannelli, salvataggio e
# ripristino (strumenti/tmux.sh, guida in docs/tmux.md). Una domanda sola, salvata: gli avvii automatici
# (ogni terminale apre la sessione, sessione all'accensione, terminale all'accesso grafico).
# Senza sudo va lo stesso: manca solo il salvataggio allo spegnimento (servizio di sistema).
# Da sola: ./sezioni/04-terminale.sh [--chiedi] [--predefinite] [--senza-sudo]

# shellcheck source=../lib/comune.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/comune.sh"

sezione_terminale() {
    local modo=--no-autostart
    installa_pacchetti tmux git python3
    if ! ha tmux; then
        avviso "tmux non c'e' ancora (lo installa l'admin): rilancia la sezione dopo."
        return 0
    fi
    info "Avvii automatici: ogni terminale (anche ssh) apre la sessione tmux \"${TMUX_SESSION:-ufficio}\", che parte"
    info "all'accensione e riparte se cade; sul pc il terminale si apre gia' collegato all'accesso grafico."
    if chiedi_sn terminale.autostart "Installare gli avvii automatici di tmux?" S; then
        modo=--autostart
    fi
    SUDO_OK="$SUDO_OK" bash "$LINUX_SETUP_DIR/strumenti/tmux.sh" "$modo"
    annota "✅ terminale: tmux configurato, avvii automatici $([ "$modo" = --autostart ] && echo si || echo no) (guida: docs/tmux.md)"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_terminale "$@"
fi
