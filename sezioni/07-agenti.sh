#!/bin/bash
# 07-agenti.sh — agent da terminale, tutti nella home (niente sudo):
#   Claude Code   installer ufficiale (https://claude.ai/install.sh) in ~/.local/bin, si aggiorna da solo
#   Codex CLI     npm install -g @openai/codex (Node LTS con nvm)
#   agy           Antigravity CLI di Google, installer ufficiale (https://antigravity.google/cli/install.sh)
#   Copilot CLI   npm install -g @github/copilot (serve Node 22 o piu')
# Claude Code: chat mai cancellate dopo 30 giorni (cleanupPeriodDays) e status line con modello, contesto
# e limiti. agy: a richiesta la sandbox della modalita' auto (strumenti/agy-sandbox.sh, sudo).
# Poi, solo se si risponde di si', gli strumenti per agenti dai repository GitHub dell'account GITHUB_PROPRIETARIO
# (elenco in lib/comune.sh, STRUMENTI_PERSONALI_LISTA per cambiarlo),
# clonati con gh in ~/coding/<account>: servono gli accessi a GitHub (login.sh); se mancano, si rimandano.
# Gli accessi agli agent si fanno con login.sh.
# Da sola: ./sezioni/07-agenti.sh [--chiedi] [--predefinite] [--senza-sudo] [--ruolo pc|server]

# shellcheck source=../lib/comune.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/comune.sh"

# scarica un installer ufficiale in un file e poi lo esegue (mai a meta' se il download si interrompe)
esegui_installer() {  # $1 nome, $2 URL https, resto: opzioni di curl
    local nome="$1" url="$2" f rc=0
    shift 2
    f="$(mktemp)"
    curl -fsSL --proto '=https' "$@" -o "$f" "$url" || { rm -f "$f"; avviso "$nome: download dell'installer non riuscito ($url)"; return 0; }
    passo "Installer ufficiale di $nome ($url)"
    bash "$f" || rc=$?
    rm -f "$f"
    [ "$rc" -eq 0 ] || avviso "$nome: installer finito con il codice $rc. Riprova con: curl -fsSL $url | bash"
    return 0
}

# Copilot CLI vero (npm), non il rimando che installa VS Code in /usr/bin/copilot
copilot_vero() { ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; }

claude_code() {
    if ha claude; then
        ok "Claude Code gia' installato: $(claude --version 2>/dev/null) (si aggiorna da solo)"
        return 0
    fi
    chiedi_sn agenti.claude "Installare Claude Code?" S || return 0
    esegui_installer "Claude Code" https://claude.ai/install.sh
    ha claude && ok "Claude Code: $(claude --version 2>/dev/null)"
    return 0
}

codex_cli() {
    carica_nvm || true
    if ha codex; then
        ok "Codex gia' installato: $(codex --version 2>/dev/null)"
        return 0
    fi
    chiedi_sn agenti.codex "Installare Codex CLI (OpenAI)?" S || return 0
    assicura_node
    passo "npm install -g @openai/codex"
    npm install -g --silent @openai/codex >/dev/null || { avviso "Codex non installato: riprova con npm install -g @openai/codex"; return 0; }
    ok "Codex: $(codex --version 2>/dev/null)"
}

agy_cli() {
    if ha agy; then
        ok "agy (Antigravity) gia' installato: $(agy --version 2>/dev/null | head -1)"
    else
        chiedi_sn agenti.agy "Installare agy (Antigravity CLI di Google)?" S || return 0
        # l'installer verifica l'hash SHA-512 del pacchetto prima di installarlo
        esegui_installer "agy (Antigravity)" https://antigravity.google/cli/install.sh --compressed
        ha agy || return 0
        ok "agy: $(agy --version 2>/dev/null | head -1)"
    fi
    # Da Ubuntu 24.04 la modalita' auto di agy non trova la sandbox (namespace utente limitati da AppArmor)
    if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ] && [ "$SUDO_OK" = 1 ]; then
        info "agy in modalita' auto vuole i namespace utente, che Ubuntu limita: sbloccarli toglie una difesa"
        info "del kernel contro alcuni exploit (come su Ubuntu 22.04 e Debian). Dettagli in strumenti/agy-sandbox.sh."
        if chiedi_sn agenti.agy-sandbox "Sbloccare la sandbox di agy (kernel.apparmor_restrict_unprivileged_userns=0)?" N; then
            bash "$LINUX_SETUP_DIR/strumenti/agy-sandbox.sh"
        fi
    fi
}

copilot_cli() {
    carica_nvm || true
    if copilot_vero; then
        ok "GitHub Copilot CLI gia' installato: $(copilot --version 2>/dev/null | head -1)"
        return 0
    fi
    chiedi_sn agenti.copilot "Installare GitHub Copilot CLI?" S || return 0
    assicura_node
    passo "npm install -g @github/copilot"
    npm install -g --silent @github/copilot >/dev/null || { avviso "Copilot CLI non installato: riprova con npm install -g @github/copilot"; return 0; }
    hash -r
    ok "Copilot CLI: $(copilot --version 2>/dev/null | head -1)"
}

# ---------- impostazioni di Claude Code ----------
# imposta_claude FILTRO_JQ — modifica ~/.claude/settings.json (copia di prima accanto), solo se e' JSON valido
imposta_claude() {
    local s="$HOME/.claude/settings.json" tmp
    if [ -s "$s" ] && ! jq -e . "$s" >/dev/null 2>&1; then
        avviso "$s non e' JSON valido: non lo tocco."
        return 1
    fi
    mkdir -p "$HOME/.claude"
    [ -s "$s" ] && cp "$s" "$s.bak-$(date +%Y%m%d-%H%M%S)"
    tmp="$(mktemp)"
    if { [ -s "$s" ] && cat "$s" || echo '{}'; } | jq "$@" > "$tmp" && jq -e . "$tmp" >/dev/null; then
        mv "$tmp" "$s"
    else
        rm -f "$tmp"
        avviso "Impostazione di Claude Code non applicata."
        return 1
    fi
}

impostazioni_claude() {
    local s="$HOME/.claude/settings.json" dst="$HOME/.claude/statusline-command.sh" cmd
    ha claude || [ -d "$HOME/.claude" ] || return 0
    ha jq || { avviso "Impostazioni di Claude Code: serve jq (sezione base)."; return 0; }
    info "Claude Code: chat mai cancellate (di serie spariscono dopo 30 giorni) e status line con modello,"
    info "contesto usato e limiti di 5 ore e 7 giorni."
    chiedi_sn agenti.impostazioni-claude "Applicare queste impostazioni di Claude Code?" S || return 0
    # 73000 giorni = circa 200 anni; lo 0 non e' ammesso
    if [ "$(jq -r '.cleanupPeriodDays // empty' "$s" 2>/dev/null)" = 73000 ]; then
        ok "Claude Code: chat mai cancellate (gia' impostato)"
    else
        imposta_claude '.cleanupPeriodDays = 73000' && ok "Claude Code: chat mai cancellate (cleanupPeriodDays 73000)"
    fi
    copia_se_diverso "$LINUX_SETUP_DIR/strumenti/claude-statusline.sh" "$dst" 0755 >/dev/null
    cmd="bash $dst"
    if [ "$(jq -r '.statusLine.command // empty' "$s" 2>/dev/null)" = "$cmd" ]; then
        ok "Claude Code: status line gia' impostata"
    elif [ -n "$(jq -r '.statusLine.command // empty' "$s" 2>/dev/null)" ]; then
        info "Claude Code ha gia' un'altra status line: la lascio ($(jq -r '.statusLine.command' "$s"))."
    else
        # $c e' una variabile di jq, non della shell
        # shellcheck disable=SC2016
        imposta_claude --arg c "$cmd" '.statusLine = {type: "command", command: $c}' && ok "Claude Code: status line impostata"
    fi
}

# ---------- strumenti personali ----------
# Chiamata anche da setup.sh dopo gli accessi, se qui era stata rimandata.
strumenti_personali() {
    local r dir args target
    if ! ha gh || ! gh auth status >/dev/null 2>&1; then
        touch "$STATO_DIR/strumenti-rinviati"
        avviso "Strumenti personali: gh non ha ancora l'accesso a GitHub. Si fanno dopo gli accessi (login.sh)."
        da_fare "Strumenti personali: dopo ./login.sh rilancia ./setup.sh --sezione agenti"
        return 0
    fi
    rm -f "$STATO_DIR/strumenti-rinviati"
    if ! gh repo view "$GITHUB_PROPRIETARIO/${STRUMENTI_PERSONALI[0]}" >/dev/null 2>&1; then
        avviso "Non trovo i repository di $GITHUB_PROPRIETARIO (o l'account di gh non li vede): salto gli strumenti personali."
        info "Con un secondo account: gh auth login, poi gh auth switch, e rilancia la sezione."
        return 0
    fi
    mkdir -p "$CARTELLA_CODICE"
    for r in "${STRUMENTI_PERSONALI[@]}"; do
        dir="$CARTELLA_CODICE/$r"
        args=()
        if [ -d "$dir/.git" ]; then
            if [ -z "$(git -C "$dir" status --porcelain 2>/dev/null)" ]; then
                git -C "$dir" pull --ff-only -q || avviso "$r: git pull non riuscito, resta la versione che c'e'"
            else
                info "$r: ci sono modifiche locali in $dir, non aggiorno"
            fi
        else
            passo "gh repo clone $GITHUB_PROPRIETARIO/$r"
            gh repo clone "$GITHUB_PROPRIETARIO/$r" "$dir" -- -q || { avviso "$r: clone non riuscito"; continue; }
        fi
        case "$r" in
            agents-account-switcher)
                target="$HOME/.local/bin/claude-account"
                if { [ -e "$target" ] || [ -L "$target" ]; } && [ "$(readlink "$target" 2>/dev/null)" != "$dir/src/claude_account.py" ]; then
                    args=(--replace)
                fi ;;
            agents-codex-autoresume)
                ha codex || { info "$r: serve Codex, salto"; continue; } ;;
        esac
        [ -f "$dir/install.sh" ] || { avviso "$r: manca install.sh"; continue; }
        passo "$r: install.sh ${args[*]:-}"
        (cd "$dir" && bash ./install.sh ${args[@]+"${args[@]}"}) || avviso "$r: install.sh non riuscito"
    done
    annota "✅ agenti: strumenti personali di $GITHUB_PROPRIETARIO in $CARTELLA_CODICE"
}

sezione_agenti() {
    assicura_local_bin_nel_path
    claude_code
    codex_cli
    agy_cli
    copilot_cli
    impostazioni_claude
    info "Strumenti personali: repository di $GITHUB_PROPRIETARIO (bridge Telegram/Discord, cambio account"
    info "di Claude, ripresa automatica di Codex, chatport, ricerca nelle chat), in $CARTELLA_CODICE."
    if chiedi_sn agenti.personali "Installare gli strumenti personali di $GITHUB_PROPRIETARIO?" N; then
        strumenti_personali
    fi
    annota "✅ agenti: claude $(ha claude && echo si || echo no), codex $(ha codex && echo si || echo no), agy $(ha agy && echo si || echo no), copilot $(copilot_vero && echo si || echo no)"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_agenti "$@"
fi
