#!/bin/bash
# update.sh — aggiorna il PC e la configurazione di agents-pc-setup, senza domande:
#   1. agents-pc-setup stesso (git pull, se non ci sono modifiche locali)
#   2. sistema con apt (resta sulla stessa versione: mai do-release-upgrade), snap, Flathub
#   3. pipx, Codex, Copilot CLI, Claude Code, agy, strumenti personali (git pull + install.sh)
#   4. connector Twingate: scarica l'immagine nuova ma NON lo ricrea (l'accesso remoto cadrebbe):
#      dice il comando da lanciare (twingate-connector update)
#   5. plugin di tmux, e di nuovo tmux.sh e le difese di memoria per gli agent, se li avevi scelti;
#      gli strumenti installati in ~/.local/bin (anche remote-pcs, che riscrive icone e ssh): cosi' il PC
#      prende anche le novita' della configurazione, non solo i programmi
#   6. firmware (fwupd): dice se ci sono aggiornamenti, non li installa
# Senza sudo salta apt, snap e Flathub di sistema.
# Uso:  ./update.sh [--lang en|it]   (in un terminale: chiede la password di sudo, se c'e')

# Niente -e: un aggiornamento che non riesce lo dice e si passa al successivo.
# ok, info e avviso tornano sempre 0, quindi "prova && ok ... || avviso ..." e' un if/else.
# shellcheck disable=SC2015
set -uo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
. "$QUI/lib/common.sh"

leggi_opzioni_comuni "$@"
if [ ${#ARGOMENTI_RESTANTI[@]} -gt 0 ]; then
    case "${ARGOMENTI_RESTANTI[0]}" in
        -h|--help) t "Usage: ./update.sh [--lang en|it]   updates the PC and the agents-pc-setup configuration, with no questions" \
                     "Uso: ./update.sh [--lang en|it]   aggiorna il PC e la configurazione di agents-pc-setup, senza domande"
                   echo; exit 0 ;;
        *) muori "Unknown options: ${ARGOMENTI_RESTANTI[*]}" "Opzioni sconosciute: ${ARGOMENTI_RESTANTI[*]}" ;;
    esac
fi
[ "$(id -u)" != 0 ] || muori "Do not run it as root." "Non lanciarlo come root."

echo "📥 1. agents-pc-setup..."
if [ -d "$QUI/.git" ] && git -C "$QUI" remote get-url origin >/dev/null 2>&1; then
    if [ -z "$(git -C "$QUI" status --porcelain)" ]; then
        prima="$(git -C "$QUI" rev-parse HEAD)"
        git -C "$QUI" pull -q --ff-only || avviso "git pull of agents-pc-setup failed" "git pull di agents-pc-setup non riuscito"
        if [ "$prima" != "$(git -C "$QUI" rev-parse HEAD)" ]; then
            ok "agents-pc-setup updated: running the new version" "agents-pc-setup aggiornato: rilancio la versione nuova"
            exec bash "$QUI/update.sh" "$@"
        fi
        ok "agents-pc-setup already up to date" "agents-pc-setup gia' aggiornato"
    else
        info "agents-pc-setup has local changes: not updating it" "agents-pc-setup ha modifiche locali: non lo aggiorno"
    fi
fi
inizia_stato
prepara_sudo
carica_nvm >/dev/null 2>&1 || true

echo "🔄 2. $(t System Sistema)..."
if [ "$SUDO_OK" = 1 ]; then
    sudo apt-get update -q && sudo env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
        && sudo apt-get autoremove --purge -y -q || avviso "apt did not get to the end" "apt non e' arrivato in fondo"
    ha snap && { sudo snap refresh || avviso "snap refresh failed" "snap refresh non riuscito"; }
    ha flatpak && { sudo flatpak update -y --noninteractive || true; }
else
    info "Without sudo: the admin updates apt and snap." "Senza sudo: apt e snap li aggiorna l'admin."
fi
ha flatpak && { flatpak update --user -y --noninteractive >/dev/null 2>&1 || true; }

echo "🤖 3. $(t "Agents and tools" "Agent e strumenti")..."
ha pipx && { pipx upgrade-all >/dev/null 2>&1 && ok "pipx packages updated" "pacchetti pipx aggiornati" || true; }
if ha npm; then
    ha codex && { npm install -g --silent @openai/codex@latest >/dev/null && ok "Codex $(codex --version 2>/dev/null)" || avviso "Codex not updated" "Codex non aggiornato"; }
    if ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; then
        npm install -g --silent @github/copilot@latest >/dev/null && ok "Copilot CLI updated" "Copilot CLI aggiornato" || avviso "Copilot CLI not updated" "Copilot CLI non aggiornato"
    fi
    ha func && [[ "$(command -v func)" == "$HOME/.nvm/"* ]] && { npm install -g --silent azure-functions-core-tools@4 >/dev/null 2>&1 || true; }
fi
ha claude && { claude update >/dev/null 2>&1 && ok "Claude Code $(claude --version 2>/dev/null)" || avviso "claude update failed" "claude update non riuscito"; }
ha agy && { agy update >/dev/null 2>&1 && ok "agy $(agy --version 2>/dev/null | head -1)" || avviso "agy update failed" "agy update non riuscito"; }
# personal tools: only the ones cloned on this PC (git pull + install.sh); one removed is not cloned again
presenti=()
for r in "${STRUMENTI_PERSONALI[@]}"; do [ -d "$CARTELLA_CODICE/$r/.git" ] && presenti+=("$r"); done
if [ "${#presenti[@]}" -gt 0 ]; then
    # shellcheck source=sections/07-agents.sh
    . "$QUI/sections/07-agents.sh"
    STRUMENTI_PERSONALI=("${presenti[@]}")
    if gh auth status >/dev/null 2>&1; then
        ( set -e; strumenti_personali ) || avviso "personal tools not updated" "strumenti personali non aggiornati"
    else
        # without gh the public ones still update with git; the private ones need gh auth login
        for r in "${presenti[@]}"; do
            if git -C "$CARTELLA_CODICE/$r" pull -q --ff-only 2>/dev/null && [ -f "$CARTELLA_CODICE/$r/install.sh" ]; then
                (cd "$CARTELLA_CODICE/$r" && bash ./install.sh >/dev/null 2>&1) && ok "$r" || avviso "$r: install.sh failed" "$r: install.sh non riuscito"
            else
                avviso "$r: git pull failed (private repository? gh auth login)" "$r: git pull non riuscito (repository privato? gh auth login)"
            fi
        done
    fi
fi

if ha docker && docker info >/dev/null 2>&1; then
    echo "🐳 4. $(t "Twingate connector" "Connector Twingate")..."
    for c in $(docker ps -a --format '{{.Names}} {{.Image}}' | awk '$1 ~ /^twingate-/ || $2 ~ /^twingate\/connector/ {print $1}'); do
        img="$(docker inspect -f '{{.Config.Image}}' "$c")"
        vecchia="$(docker inspect -f '{{.Image}}' "$c")"
        docker pull -q "$img" >/dev/null || { avviso "docker pull $img failed" "docker pull $img non riuscito"; continue; }
        if [ "$(docker image inspect -f '{{.Id}}' "$img")" != "$vecchia" ]; then
            info "Connector $c: there is a new version. When you can lose remote access for ~10 s:" \
                 "Connector $c: c'e' una versione nuova. Quando puoi perdere l'accesso remoto per ~10 s:"
            info "   twingate-connector update"
        else
            ok "Connector $c already up to date" "Connector $c gia' aggiornato"
        fi
    done
fi

echo "🪟 5. $(t "tmux and configuration" "tmux e configurazione")..."
for p in "$HOME"/.tmux/plugins/*/; do
    [ -d "$p/.git" ] && git -C "$p" pull -q --ff-only && ok "plugin $(basename "$p")"
done
# only if tmux is still there: the update does not put back what was removed
if [ "$(scelta section.terminal)" = si ] && ha tmux; then
    if [ "$(scelta terminale.autostart)" = si ]; then modo=--autostart; else modo=--no-autostart; fi
    SUDO_OK="$SUDO_OK" bash "$QUI/tools/tmux.sh" "$modo" | tail -1
fi
if [ "$(scelta protezioni.agenti)" = si ] && ha jq; then
    bash "$QUI/tools/agent-memory.sh" | tail -1
fi
[ -f "$HOME/.claude/private-dirs.txt" ] && [ -f "$HOME/.claude/hooks/private-dirs.py" ] \
    && { bash "$QUI/tools/private-dirs.sh" | tail -1 || true; }
bash "$QUI/tools/agent-rules.sh" || true
# strumenti installati prima con il nome italiano: il nuovo prende il loro posto
for vecchio in desktop-remoto:remote-desktop sblocca-portachiavi:unlock-keyring; do
    if [ -x "$HOME/.local/bin/${vecchio%%:*}" ]; then
        copia_se_diverso "$QUI/tools/${vecchio#*:}" "$HOME/.local/bin/${vecchio#*:}" 0755 >/dev/null
        rm -f "$HOME/.local/bin/${vecchio%%:*}"
        ok "~/.local/bin/${vecchio%%:*} → ${vecchio#*:}"
    fi
done
for s in remote-desktop twingate-connector unlock-keyring remote-pcs; do
    [ -x "$HOME/.local/bin/$s" ] && [ "$(copia_se_diverso "$QUI/tools/$s" "$HOME/.local/bin/$s" 0755)" = cambiato ] \
        && ok "~/.local/bin/$s updated" "~/.local/bin/$s aggiornato"
done
[ -x "$HOME/.local/bin/remote-pcs" ] && { "$HOME/.local/bin/remote-pcs" refresh >/dev/null || avviso "remote-pcs refresh failed" "remote-pcs refresh non riuscito"; }
if [ -d "$HOME/.claude/skills/desktop-remoto" ]; then
    copia_se_diverso "$QUI/skills/remote-desktop/SKILL.md" "$HOME/.claude/skills/remote-desktop/SKILL.md" >/dev/null
    rm -rf "$HOME/.claude/skills/desktop-remoto"
fi
if [ -f "$HOME/.claude/skills/remote-desktop/SKILL.md" ]; then
    copia_se_diverso "$QUI/skills/remote-desktop/SKILL.md" "$HOME/.claude/skills/remote-desktop/SKILL.md" >/dev/null
fi
if [ -f "$HOME/.claude/statusline-command.sh" ] && grep -qsE 'agents-(pc|linux)-setup' "$HOME/.claude/statusline-command.sh"; then
    copia_se_diverso "$QUI/tools/claude-statusline.sh" "$HOME/.claude/statusline-command.sh" 0755 >/dev/null
fi

echo "🧬 6. $(t "Firmware (check only)" "Firmware (solo controllo)")..."
if ha fwupdmgr; then
    fwupdmgr get-updates --json 2>/dev/null | NESSUNO="$(t "No firmware update." "Nessun aggiornamento del firmware.")" python3 -c '
import json, os, sys
try:
    devs = json.load(sys.stdin).get("Devices", [])
except ValueError:
    devs = []
for d in devs:
    r = (d.get("Releases") or [{}])[0]
    name, cur, new, did = d.get("Name"), d.get("Version"), r.get("Version"), d.get("DeviceId")
    print(f"ℹ️ {name}: {cur} -> {new}  (sudo fwupdmgr update {did})")
if not devs:
    print("✅ " + os.environ["NESSUNO"])' || true
fi

echo "------------------------------------------------"
if riavvio_richiesto; then
    avviso "Reboot requested by: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ')" \
           "Riavvio richiesto da: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ')"
    echo "   sudo reboot   ($(t "the tmux session is saved and restored by itself" "la sessione tmux viene salvata e ripristinata da sola"))"
else
    ok "Update finished, no reboot requested." "Aggiornamento finito, nessun riavvio richiesto."
fi
