#!/bin/bash
# mac/update.sh — updates a Mac set up with mac/setup.sh, with no questions. Only what is there: what
# was removed is not put back.
#   1. agents-pc-setup itself (git pull, if there are no local changes), then the new version runs
#   2. Homebrew: brew update, brew upgrade (formulae, and the apps that do not update themselves)
#   3. agents, the installed ones: Codex (npm), Claude Code (claude update), agy (agy update)
#   4. the personal tools cloned next to agents-pc-setup: git pull + install.sh
#   5. tmux plugins and tools/tmux.sh (if tmux is there), the global agent rules
#   6. macOS updates: only listed (softwareupdate -l), never installed
# Written for the bash 3.2 of macOS, like mac/setup.sh.
#
# Usage:  mac/update.sh [--lang en|it]

set -o pipefail

QUI="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup"
SCELTE="$CONFIG_DIR/scelte"
CODE_DIR="${CODE_DIR:-$(dirname "$QUI")}"
PERSONAL_TOOLS="${PERSONAL_TOOLS:-agents-telegram-discord-bridge agents-account-switcher agents-codex-autoresume agents-chat-port agents-chat-search}"
ARGS=("$@")
LINGUA=""
WARNINGS=0

t()     { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
title() { printf '\n%s\n' "$(t "$@")"; }
ok()    { echo "✅ $(t "$@")"; }
info()  { echo "ℹ️  $(t "$@")"; }
warn()  { echo "⚠️ $(t "$@")"; WARNINGS=$((WARNINGS + 1)); }
has()   { command -v "$1" >/dev/null 2>&1; }
scelta() { [ -f "$SCELTE" ] && grep -m1 "^$1=" "$SCELTE" | cut -d= -f2-; }

while [ $# -gt 0 ]; do
    case "$1" in
        --lang) LINGUA="${2:-}"; shift ;;
        -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $1 (--help)" >&2; exit 2 ;;
    esac
    shift
done
[ "$(uname -s)" = Darwin ] || { echo "This is the update for macOS: on Ubuntu use ./update.sh" >&2; exit 1; }
[ -n "$LINGUA" ] || LINGUA="$(scelta lingua)"
[ -n "$LINGUA" ] || case "${LANG:-}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac
export LINUX_SETUP_LANG="$LINGUA"

# Homebrew first in the PATH: its bash 5 runs the tools of this repository and of the personal tools
BREW=""
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && BREW="$b" && break; done
[ -n "$BREW" ] && eval "$("$BREW" shellenv)"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac

# ---------- 1. agents-pc-setup ----------
title "📥 1. agents-pc-setup"
if [ -z "${AGENTS_PC_SETUP_UPDATED:-}" ] && [ -d "$QUI/.git" ]; then
    if [ -z "$(git -C "$QUI" status --porcelain)" ]; then
        before="$(git -C "$QUI" rev-parse HEAD)"
        if git -C "$QUI" pull -q --ff-only; then
            if [ "$before" != "$(git -C "$QUI" rev-parse HEAD)" ]; then
                ok "agents-pc-setup updated: running the new version" "agents-pc-setup aggiornato: rilancio la versione nuova"
                AGENTS_PC_SETUP_UPDATED=1 exec /bin/bash "$QUI/mac/update.sh" ${ARGS[@]+"${ARGS[@]}"}
            fi
            ok "agents-pc-setup already up to date" "agents-pc-setup gia' aggiornato"
        else
            warn "git pull of agents-pc-setup failed" "git pull di agents-pc-setup non riuscito"
        fi
    else
        info "agents-pc-setup has local changes: not updating it" "agents-pc-setup ha modifiche locali: non lo aggiorno"
    fi
fi

# ---------- 2. Homebrew ----------
title "🍺 2. Homebrew"
if [ -n "$BREW" ]; then
    if brew update >/dev/null 2>&1; then
        # the formulae and the apps that do not update themselves (the others keep doing it alone)
        if brew upgrade; then ok "Homebrew: everything up to date" "Homebrew: tutto aggiornato"; else warn "brew upgrade did not finish: see above" "brew upgrade non e' finito: vedi sopra"; fi
    else
        warn "brew update failed (network?)" "brew update non riuscito (rete?)"
    fi
else
    warn "Homebrew not found: run mac/setup.sh" "Homebrew non trovato: lancia mac/setup.sh"
fi
hash -r

# ---------- 3. agents ----------
title "🤖 3. Agents" "🤖 3. Agent"
if has codex && has npm; then
    if npm install -g --silent @openai/codex@latest >/dev/null 2>&1; then ok "Codex $(codex --version 2>/dev/null)"; else warn "Codex not updated" "Codex non aggiornato"; fi
fi
if has claude; then
    if claude update >/dev/null 2>&1; then ok "Claude Code $(claude --version 2>/dev/null)"; else warn "claude update failed" "claude update non riuscito"; fi
fi
if has agy; then
    if agy update >/dev/null 2>&1; then ok "agy $(agy --version 2>/dev/null | head -n 1)"; else warn "agy update failed" "agy update non riuscito"; fi
fi

# ---------- 4. personal tools ----------
title "🧰 4. Personal tools" "🧰 4. Strumenti personali"
found=0
for r in $PERSONAL_TOOLS; do
    dir="$CODE_DIR/$r"
    # only the ones cloned on this Mac: a removed one is not cloned again
    [ -d "$dir/.git" ] || continue
    found=1
    if [ -n "$(git -C "$dir" status --porcelain)" ]; then
        info "$r: local changes, not updating it" "$r: modifiche locali, non lo aggiorno"
        continue
    fi
    if ! git -C "$dir" pull -q --ff-only; then
        warn "$r: git pull failed (private repository? gh auth login)" "$r: git pull non riuscito (repository privato? gh auth login)"
        continue
    fi
    if [ -f "$dir/install.sh" ]; then
        if (cd "$dir" && bash ./install.sh >/dev/null 2>&1); then ok "$r"; else warn "$r: install.sh failed (run it by hand to see why)" "$r: install.sh non riuscito (lancialo a mano per vedere perche')"; fi
    else
        ok "$r"
    fi
done
[ "$found" = 1 ] || info "none in $CODE_DIR" "nessuno in $CODE_DIR"

# ---------- 5. tmux and configuration ----------
title "🪟 5. tmux and configuration" "🪟 5. tmux e configurazione"
for p in "$HOME"/.tmux/plugins/*/; do
    [ -d "$p/.git" ] && git -C "$p" pull -q --ff-only 2>/dev/null && ok "plugin $(basename "$p")"
done
if has tmux; then
    # the session at login only where it is already there (a removed one is not put back)
    if ls "$HOME"/Library/LaunchAgents/com.agents-pc-setup.tmux-*.plist >/dev/null 2>&1; then
        bash "$QUI/tools/tmux.sh" --autostart | tail -n 1
    else
        bash "$QUI/tools/tmux.sh" --no-autostart | tail -n 1
    fi
fi
# remote-pcs: only where it is already installed; rewrites its icons and ssh configuration
if [ -e "$HOME/.local/bin/remote-pcs" ]; then
    ln -sf "$QUI/tools/remote-pcs-mac" "$HOME/.local/bin/remote-pcs"
    bash "$QUI/tools/remote-pcs-mac" refresh >/dev/null 2>&1 && ok "remote-pcs: icons and ssh rewritten" "remote-pcs: icone e ssh riscritti"
fi
bash "$QUI/tools/agent-rules.sh" | sed 's/^/   /'

# ---------- 6. macOS ----------
title "🍎 6. macOS (check only)" "🍎 6. macOS (solo controllo)"
updates="$(softwareupdate -l 2>&1 | sed -n 's/^[[:space:]]*\* Label: //p')"
if [ -n "$updates" ]; then
    info "macOS updates to install (System Settings > General > Software Update):" \
         "Aggiornamenti di macOS da installare (Impostazioni di Sistema > Generali > Aggiornamento software):"
    printf '%s\n' "$updates" | sed 's/^/   - /'
else
    ok "macOS up to date" "macOS aggiornato"
fi

echo
if [ "$WARNINGS" -eq 0 ]; then
    echo "🏁 $(t "Done." "Fatto.")"
else
    echo "🏁 $(t "Done, with $WARNINGS warnings (see above)." "Fatto, con $WARNINGS avvisi (vedi sopra).")"
fi
