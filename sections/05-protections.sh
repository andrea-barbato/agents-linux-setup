#!/bin/bash
# 05-protections.sh — difese contro i blocchi da memoria esaurita, per il PC e per gli agent:
#   - sistema (sudo): zram, earlyoom con una politica adatta al ruolo, sysctl (tools/system-memory.sh);
#   - agent (nella home): tetto di memoria per sessione di Claude Code, hook che ferma i comandi pesanti
#     con la RAM quasi finita, regole sui test per Codex (tools/agent-memory.sh);
#   - a richiesta, cartelle private che Claude Code non deve leggere (tools/private-dirs.sh);
#   - solo se c'e' una scheda NVIDIA: controlla che il driver funzioni e, se no, propone quello consigliato.
# Da sola: ./sections/05-protections.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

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
        per_admin "sudo apt install -y earlyoom systemd-zram-generator   # $(t "out of memory; full setup: tools/system-memory.sh of agents-linux-setup" "memoria esaurita; configurazione completa: tools/system-memory.sh di agents-linux-setup")"
        return 0
    fi
    info "zram (compressed swap in RAM) + earlyoom (closes ONE process before the PC freezes), policy $politica." \
         "zram (swap compressa in RAM) + earlyoom (chiude UN processo prima che il PC si blocchi), politica $politica."
    if chiedi_sn protezioni.memoria "Turn on the protection against running out of memory?" "Attivare la protezione dalla memoria esaurita?" S; then
        EARLYOOM_POLICY="$politica" bash "$LINUX_SETUP_DIR/tools/system-memory.sh"
        annota "✅ protections: zram + earlyoom ($politica)" "✅ protezioni: zram + earlyoom ($politica)"
    fi
}

memoria_agenti() {
    if ! ha jq; then
        avviso "Defenses for the agents: jq is needed (base section). Skipping." "Difese per gli agent: serve jq (sezione base). Salto."
        return 0
    fi
    info "Claude Code: memory cap per session and a hook that stops heavy tests with less than 512 MB free." \
         "Claude Code: tetto di memoria per sessione e hook che ferma i test pesanti con meno di 512 MB liberi."
    if chiedi_sn protezioni.agenti "Turn on the memory defenses for the agents?" "Attivare le difese di memoria per gli agent?" S; then
        bash "$LINUX_SETUP_DIR/tools/agent-memory.sh"
        annota "✅ protections: memory defenses for the agents (memguard)" "✅ protezioni: difese di memoria per gli agent (memguard)"
    fi
}

cartelle_private() {
    if ! ha jq || ! ha python3; then
        return 0
    fi
    info "Private folders: a hook stops Claude Code from reading them (list in ~/.claude/private-dirs.txt)." \
         "Cartelle private: un hook impedisce a Claude Code di leggerle (elenco in ~/.claude/private-dirs.txt)."
    if chiedi_sn protezioni.cartelle-private "Install the private folders hook?" "Installare l'hook delle cartelle private?" N; then
        bash "$LINUX_SETUP_DIR/tools/private-dirs.sh"
        da_fare "Private folders: add them with $LINUX_SETUP_DIR/tools/private-dirs.sh ~/folder" \
                "Cartelle private: aggiungile con $LINUX_SETUP_DIR/tools/private-dirs.sh ~/cartella"
        annota "✅ protections: private folders hook" "✅ protezioni: hook delle cartelle private"
    fi
}

nvidia() {
    local g
    ha_nvidia || return 0
    if ha nvidia-smi && nvidia-smi >/dev/null 2>&1; then
        g="$(nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null | head -1)" || true
        ok "NVIDIA card: driver working ($g)" "Scheda NVIDIA: driver attivo ($g)"
        return 0
    fi
    avviso "There is an NVIDIA card but its driver does not respond (nvidia-smi)." \
           "C'e' una scheda NVIDIA ma il suo driver non risponde (nvidia-smi)."
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo ubuntu-drivers install   # $(t "recommended NVIDIA driver, then reboot" "driver NVIDIA consigliato, poi riavvio")"
        return 0
    fi
    installa_pacchetti ubuntu-drivers-common
    ubuntu-drivers devices 2>/dev/null | grep -E 'driver|recommended' | sed 's/^/   /' || true
    if chiedi_sn protezioni.nvidia "Install the recommended NVIDIA driver (ubuntu-drivers install)?" \
        "Installare il driver NVIDIA consigliato (ubuntu-drivers install)?" S; then
        sudo ubuntu-drivers install
        da_fare "Reboot to use the NVIDIA driver" "Riavvia per usare il driver NVIDIA"
        annota "✅ protections: NVIDIA driver installed (needs a reboot)" "✅ protezioni: driver NVIDIA installato (serve un riavvio)"
    fi
}

sezione_protections() {
    memoria_sistema
    memoria_agenti
    cartelle_private
    nvidia
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_protections "$@"
fi
