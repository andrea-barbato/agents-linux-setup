#!/bin/bash
# 05-protezioni.sh — difese contro i blocchi da memoria esaurita, per il PC e per gli agent:
#   - sistema (sudo): zram, earlyoom con una politica adatta al ruolo, sysctl (strumenti/memoria-sistema.sh);
#   - agent (nella home): tetto di memoria per sessione di Claude Code, hook che ferma i comandi pesanti
#     con la RAM quasi finita, regole sui test per Codex (strumenti/memoria-agenti.sh);
#   - a richiesta, cartelle private che Claude Code non deve leggere (strumenti/cartelle-private.sh);
#   - solo se c'e' una scheda NVIDIA: controlla che il driver funzioni e, se no, propone quello consigliato.
# Da sola: ./sezioni/05-protezioni.sh [--chiedi] [--predefinite] [--senza-sudo] [--ruolo pc|server]

# shellcheck source=../lib/comune.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/comune.sh"

# scheda video NVIDIA (vendor 0x10de, classe "display" 0x03xxxx)?
ha_nvidia() {
    local d
    for d in /sys/bus/pci/devices/*; do
        [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] && [[ "$(cat "$d/class" 2>/dev/null)" == 0x03* ]] && return 0
    done
    return 1
}

memoria_sistema() {
    local politica=desktop-first
    [ "$RUOLO" = server ] && politica=agents-first
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo apt install -y earlyoom systemd-zram-generator   # memoria esaurita; configurazione completa: strumenti/memoria-sistema.sh di agents-linux-setup"
        return 0
    fi
    info "zram (swap compressa in RAM) + earlyoom (chiude UN processo prima che il PC si blocchi), politica $politica."
    if chiedi_sn protezioni.memoria "Attivare la protezione dalla memoria esaurita?" S; then
        EARLYOOM_POLICY="$politica" bash "$LINUX_SETUP_DIR/strumenti/memoria-sistema.sh"
        annota "✅ protezioni: zram + earlyoom ($politica)"
    fi
}

memoria_agenti() {
    if ! ha jq; then
        avviso "Difese per gli agent: serve jq (sezione base). Salto."
        return 0
    fi
    info "Claude Code: tetto di memoria per sessione e hook che ferma i test pesanti con meno di 512 MB liberi."
    if chiedi_sn protezioni.agenti "Attivare le difese di memoria per gli agent?" S; then
        bash "$LINUX_SETUP_DIR/strumenti/memoria-agenti.sh"
        annota "✅ protezioni: difese di memoria per gli agent (memguard)"
    fi
}

cartelle_private() {
    if ! ha jq || ! ha python3; then
        return 0
    fi
    info "Cartelle private: un hook impedisce a Claude Code di leggerle (elenco in ~/.claude/private-dirs.txt)."
    if chiedi_sn protezioni.cartelle-private "Installare l'hook delle cartelle private?" N; then
        bash "$LINUX_SETUP_DIR/strumenti/cartelle-private.sh"
        da_fare "Cartelle private: aggiungile con $LINUX_SETUP_DIR/strumenti/cartelle-private.sh ~/cartella"
        annota "✅ protezioni: hook delle cartelle private"
    fi
}

nvidia() {
    ha_nvidia || return 0
    if ha nvidia-smi && nvidia-smi >/dev/null 2>&1; then
        ok "Scheda NVIDIA: driver attivo ($(nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null | head -1))"
        return 0
    fi
    avviso "C'e' una scheda NVIDIA ma il suo driver non risponde (nvidia-smi)."
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo ubuntu-drivers install   # driver NVIDIA consigliato, poi riavvio"
        return 0
    fi
    installa_pacchetti ubuntu-drivers-common
    ubuntu-drivers devices 2>/dev/null | grep -E 'driver|recommended' | sed 's/^/   /' || true
    if chiedi_sn protezioni.nvidia "Installare il driver NVIDIA consigliato (ubuntu-drivers install)?" S; then
        sudo ubuntu-drivers install
        da_fare "Riavvia per usare il driver NVIDIA"
        annota "✅ protezioni: driver NVIDIA installato (serve un riavvio)"
    fi
}

sezione_protezioni() {
    memoria_sistema
    memoria_agenti
    cartelle_private
    nvidia
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_protezioni "$@"
fi
