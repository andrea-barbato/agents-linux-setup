#!/bin/bash
# aggiorna.sh — aggiorna il PC e la configurazione di agents-linux-setup, senza domande:
#   1. agents-linux-setup stesso (git pull, se non ci sono modifiche locali)
#   2. sistema con apt (resta sulla stessa versione: mai do-release-upgrade), snap, Flathub
#   3. pipx, Codex, Copilot CLI, Claude Code, agy, strumenti personali (git pull + install.sh)
#   4. connector Twingate: scarica l'immagine nuova ma NON lo ricrea (l'accesso remoto cadrebbe):
#      dice il comando da lanciare (twingate-connector aggiorna)
#   5. plugin di tmux, e di nuovo tmux.sh e le difese di memoria per gli agent, se li avevi scelti:
#      cosi' il PC prende anche le novita' della configurazione, non solo i programmi
#   6. firmware (fwupd): dice se ci sono aggiornamenti, non li installa
# Senza sudo salta apt, snap e Flathub di sistema.
# Uso:  ./aggiorna.sh   (in un terminale: chiede la password di sudo, se c'e')

# Niente -e: un aggiornamento che non riesce lo dice e si passa al successivo.
# ok, info e avviso tornano sempre 0, quindi "prova && ok ... || avviso ..." e' un if/else.
# shellcheck disable=SC2015
set -uo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/comune.sh
. "$QUI/lib/comune.sh"

[ "$(id -u)" != 0 ] || muori "Non lanciarlo come root."

echo "📥 1. agents-linux-setup..."
if [ -d "$QUI/.git" ] && git -C "$QUI" remote get-url origin >/dev/null 2>&1; then
    if [ -z "$(git -C "$QUI" status --porcelain)" ]; then
        prima="$(git -C "$QUI" rev-parse HEAD)"
        git -C "$QUI" pull -q --ff-only || avviso "git pull di agents-linux-setup non riuscito"
        if [ "$prima" != "$(git -C "$QUI" rev-parse HEAD)" ]; then
            ok "agents-linux-setup aggiornato: rilancio la versione nuova"
            exec bash "$QUI/aggiorna.sh" "$@"
        fi
        ok "agents-linux-setup gia' aggiornato"
    else
        info "agents-linux-setup ha modifiche locali: non lo aggiorno"
    fi
fi
inizia_stato
prepara_sudo
carica_nvm >/dev/null 2>&1 || true

echo "🔄 2. Sistema..."
if [ "$SUDO_OK" = 1 ]; then
    sudo apt-get update -q && sudo env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
        && sudo apt-get autoremove --purge -y -q || avviso "apt non e' arrivato in fondo"
    ha snap && { sudo snap refresh || avviso "snap refresh non riuscito"; }
    ha flatpak && { sudo flatpak update -y --noninteractive || true; }
else
    info "Senza sudo: apt e snap li aggiorna l'admin."
fi
ha flatpak && { flatpak update --user -y --noninteractive >/dev/null 2>&1 || true; }

echo "🤖 3. Agent e strumenti..."
ha pipx && { pipx upgrade-all >/dev/null 2>&1 && ok "pacchetti pipx aggiornati" || true; }
if ha npm; then
    ha codex && { npm install -g --silent @openai/codex@latest >/dev/null && ok "Codex $(codex --version 2>/dev/null)" || avviso "Codex non aggiornato"; }
    if ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; then
        npm install -g --silent @github/copilot@latest >/dev/null && ok "Copilot CLI aggiornato" || avviso "Copilot CLI non aggiornato"
    fi
    ha func && [[ "$(command -v func)" == "$HOME/.nvm/"* ]] && { npm install -g --silent azure-functions-core-tools@4 >/dev/null 2>&1 || true; }
fi
ha claude && { claude update >/dev/null 2>&1 && ok "Claude Code $(claude --version 2>/dev/null)" || avviso "claude update non riuscito"; }
ha agy && { agy update >/dev/null 2>&1 && ok "agy $(agy --version 2>/dev/null | head -1)" || avviso "agy update non riuscito"; }
if [ "$(scelta agenti.personali)" = si ] && gh auth status >/dev/null 2>&1; then
    # shellcheck source=sezioni/07-agenti.sh
    . "$QUI/sezioni/07-agenti.sh"
    ( set -e; strumenti_personali ) || avviso "strumenti personali non aggiornati"
fi

if ha docker && docker info >/dev/null 2>&1; then
    echo "🐳 4. Connector Twingate..."
    for c in $(docker ps -a --format '{{.Names}} {{.Image}}' | awk '$1 ~ /^twingate-/ || $2 ~ /^twingate\/connector/ {print $1}'); do
        img="$(docker inspect -f '{{.Config.Image}}' "$c")"
        vecchia="$(docker inspect -f '{{.Image}}' "$c")"
        docker pull -q "$img" >/dev/null || { avviso "docker pull $img non riuscito"; continue; }
        if [ "$(docker image inspect -f '{{.Id}}' "$img")" != "$vecchia" ]; then
            info "Connector $c: c'e' una versione nuova. Quando puoi perdere l'accesso remoto per ~10 s:"
            info "   twingate-connector aggiorna"
        else
            ok "Connector $c gia' aggiornato"
        fi
    done
fi

echo "🪟 5. tmux e configurazione..."
for p in "$HOME"/.tmux/plugins/*/; do
    [ -d "$p/.git" ] && git -C "$p" pull -q --ff-only && ok "plugin $(basename "$p")"
done
if [ "$(scelta sezione.terminale)" = si ]; then
    if [ "$(scelta terminale.autostart)" = si ]; then modo=--autostart; else modo=--no-autostart; fi
    SUDO_OK="$SUDO_OK" bash "$QUI/strumenti/tmux.sh" "$modo" | tail -1
fi
if [ "$(scelta protezioni.agenti)" = si ] && ha jq; then
    bash "$QUI/strumenti/memoria-agenti.sh" | tail -1
fi
[ -f "$HOME/.claude/private-dirs.txt" ] && [ -f "$HOME/.claude/hooks/private-dirs.py" ] \
    && { bash "$QUI/strumenti/cartelle-private.sh" | tail -1 || true; }
for s in desktop-remoto twingate-connector sblocca-portachiavi; do
    [ -x "$HOME/.local/bin/$s" ] && [ "$(copia_se_diverso "$QUI/strumenti/$s" "$HOME/.local/bin/$s" 0755)" = cambiato ] \
        && ok "~/.local/bin/$s aggiornato"
done
if [ -f "$HOME/.claude/skills/desktop-remoto/SKILL.md" ]; then
    copia_se_diverso "$QUI/skills/desktop-remoto/SKILL.md" "$HOME/.claude/skills/desktop-remoto/SKILL.md" >/dev/null
fi
if [ -f "$HOME/.claude/statusline-command.sh" ] && grep -qs 'agents-linux-setup' "$HOME/.claude/statusline-command.sh"; then
    copia_se_diverso "$QUI/strumenti/claude-statusline.sh" "$HOME/.claude/statusline-command.sh" 0755 >/dev/null
fi

echo "🧬 6. Firmware (solo controllo)..."
if ha fwupdmgr; then
    fwupdmgr get-updates --json 2>/dev/null | python3 -c '
import json, sys
try:
    devs = json.load(sys.stdin).get("Devices", [])
except ValueError:
    devs = []
for d in devs:
    r = (d.get("Releases") or [{}])[0]
    name, cur, new, did = d.get("Name"), d.get("Version"), r.get("Version"), d.get("DeviceId")
    print(f"ℹ️ {name}: {cur} -> {new}  (sudo fwupdmgr update {did})")
if not devs:
    print("✅ Nessun aggiornamento del firmware.")' || true
fi

echo "------------------------------------------------"
if riavvio_richiesto; then
    avviso "Riavvio richiesto da: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ')"
    echo "   sudo reboot   (la sessione tmux viene salvata e ripristinata da sola)"
else
    ok "Aggiornamento finito, nessun riavvio richiesto."
fi
