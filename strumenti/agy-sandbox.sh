#!/bin/bash
# agy-sandbox.sh — Antigravity CLI (agy) in modalita' "auto" su Ubuntu 24.04 e successive (sudo).
#
# PROBLEMA: in "auto" agy esegue i comandi da solo dentro una sandbox (namespace utente, bubblewrap). Da
#   Ubuntu 24.04 i namespace utente sono vietati ai programmi senza un profilo AppArmor
#   (kernel.apparmor_restrict_unprivileged_userns=1) e agy, PRIMA di provare, legge proprio quel valore: se
#   e' 1 scrive nel log "Terminal sandbox unavailable" e --mode auto ricade in accept-edits. Un profilo
#   AppArmor per bwrap non basta: agy guarda solo il valore.
# SOLUZIONE: kernel.apparmor_restrict_unprivileged_userns=0, permanente in /etc/sysctl.d/60-agy-userns.conf.
#   E' il comportamento di Ubuntu 22.04, Debian e Fedora: qualunque programma puo' creare namespace utente.
#   Costo: meno difese contro alcuni exploit del kernel che li usano (nessun effetto sui permessi normali).
#   Mette anche "agentMode": "auto" in ~/.gemini/antigravity-cli/settings.json (copia di prima accanto).
#
# USO:  ./agy-sandbox.sh            applica (chiede la password di sudo)
#       ./agy-sandbox.sh --check    solo stato
# ROLLBACK: sudo rm /etc/sysctl.d/60-agy-userns.conf && sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=1
#           e "agentMode": "accept-edits" nel settings.json di agy.
set -euo pipefail

SYSCTL_FILE=/etc/sysctl.d/60-agy-userns.conf
SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"

restricted() { [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ]; }
sandbox_ok() { bwrap --ro-bind / / --unshare-user --unshare-pid --proc /proc true 2>/dev/null; }
mode() { jq -r '.agentMode // "accept-edits"' "$SETTINGS" 2>/dev/null || echo "?"; }

if [ "${1:-}" = "--check" ]; then
    echo "kernel.apparmor_restrict_unprivileged_userns = $(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo '?')$(restricted && echo '  ← agy non usa la sandbox' || echo '  (va bene per agy)')"
    [ -f "$SYSCTL_FILE" ] && echo "✅ $SYSCTL_FILE presente" || echo "ℹ️ $SYSCTL_FILE assente"
    sandbox_ok && echo "✅ bwrap crea la sandbox" || echo "❌ bwrap non crea la sandbox"
    echo "agy: agentMode = $(mode)"
    exit 0
fi

command -v bwrap >/dev/null || sudo apt-get install -y -q bubblewrap
command -v jq >/dev/null || sudo apt-get install -y -q jq

printf '%s\n' "# Scritto da agents-linux-setup/strumenti/agy-sandbox.sh: agy (Antigravity) in modalita' auto usa una" \
    "# sandbox a namespace utente e la considera disponibile solo con questo valore a 0." \
    "kernel.apparmor_restrict_unprivileged_userns = 0" | sudo tee "$SYSCTL_FILE" >/dev/null
sudo sysctl -q -p "$SYSCTL_FILE"
restricted && { echo "❌ Il valore e' ancora 1"; exit 1; }
echo "✅ kernel.apparmor_restrict_unprivileged_userns = 0 (permanente: $SYSCTL_FILE)"
sandbox_ok && echo "✅ bwrap crea la sandbox" || echo "⚠️ bwrap non crea la sandbox"

if [ -f "$SETTINGS" ] && [ "$(mode)" != "auto" ]; then
    cp "$SETTINGS" "$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
    tmp="$(mktemp)"
    jq '.agentMode = "auto"' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
    echo "✅ agy: agentMode = auto (copia di prima: $SETTINGS.bak-*)"
fi
echo "   Chiudi le sessioni di agy aperte e riaprile: partono in auto. Per una sola sessione: agy --mode auto"
