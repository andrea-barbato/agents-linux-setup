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

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail

SYSCTL_FILE=/etc/sysctl.d/60-agy-userns.conf
SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"

restricted() { [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ]; }
sandbox_ok() { bwrap --ro-bind / / --unshare-user --unshare-pid --proc /proc true 2>/dev/null; }
mode() { jq -r '.agentMode // "accept-edits"' "$SETTINGS" 2>/dev/null || echo "?"; }

if [ "${1:-}" = "--check" ]; then
    echo "kernel.apparmor_restrict_unprivileged_userns = $(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo '?')$(if restricted; then t '  ← agy does not use the sandbox' '  ← agy non usa la sandbox'; else t '  (fine for agy)' '  (va bene per agy)'; fi)"
    [ -f "$SYSCTL_FILE" ] && echo "✅ $SYSCTL_FILE $(t present presente)" || echo "ℹ️ $SYSCTL_FILE $(t missing assente)"
    sandbox_ok && echo "✅ $(t "bwrap creates the sandbox" "bwrap crea la sandbox")" || echo "❌ $(t "bwrap does not create the sandbox" "bwrap non crea la sandbox")"
    echo "agy: agentMode = $(mode)"
    exit 0
fi

command -v bwrap >/dev/null || sudo apt-get install -y -q bubblewrap
command -v jq >/dev/null || sudo apt-get install -y -q jq

printf '%s\n' "# Scritto da agents-pc-setup/tools/agy-sandbox.sh: agy (Antigravity) in modalita' auto usa una" \
    "# sandbox a namespace utente e la considera disponibile solo con questo valore a 0." \
    "kernel.apparmor_restrict_unprivileged_userns = 0" | sudo tee "$SYSCTL_FILE" >/dev/null
sudo sysctl -q -p "$SYSCTL_FILE"
restricted && { echo "❌ $(t "The value is still 1" "Il valore e' ancora 1")"; exit 1; }
echo "✅ kernel.apparmor_restrict_unprivileged_userns = 0 ($(t permanent permanente): $SYSCTL_FILE)"
sandbox_ok && echo "✅ $(t "bwrap creates the sandbox" "bwrap crea la sandbox")" || echo "⚠️ $(t "bwrap does not create the sandbox" "bwrap non crea la sandbox")"

if [ -f "$SETTINGS" ] && [ "$(mode)" != "auto" ]; then
    cp "$SETTINGS" "$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
    tmp="$(mktemp)"
    jq '.agentMode = "auto"' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
    echo "✅ agy: agentMode = auto ($(t "previous copy" "copia di prima"): $SETTINGS.bak-*)"
fi
echo "   $(t "Close the open agy sessions and open them again: they start in auto. For one session only: agy --mode auto" "Chiudi le sessioni di agy aperte e riaprile: partono in auto. Per una sola sessione: agy --mode auto")"
