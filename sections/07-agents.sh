#!/bin/bash
# 07-agents.sh — agent da terminale, tutti nella home (niente sudo):
#   Claude Code   installer ufficiale (https://claude.ai/install.sh) in ~/.local/bin, si aggiorna da solo
#   Codex CLI     npm install -g @openai/codex (Node LTS con nvm)
#   agy           Antigravity CLI di Google, installer ufficiale (https://antigravity.google/cli/install.sh)
#   Copilot CLI   npm install -g @github/copilot (serve Node 22 o piu')
# Claude Code: chat mai cancellate dopo 30 giorni (cleanupPeriodDays) e status line con modello, contesto
# e limiti. agy: a richiesta la sandbox della modalita' auto (tools/agy-sandbox.sh, sudo).
# Poi, solo se si risponde di si', gli strumenti per agenti dai repository GitHub dell'account GITHUB_OWNER
# (elenco in lib/common.sh, PERSONAL_TOOLS per cambiarlo),
# clonati con gh accanto ad agents-pc-setup (CODE_DIR): servono gli accessi a GitHub (login.sh); se mancano, si rimandano.
# Gli accessi agli agent si fanno con login.sh.
# Da sola: ./sections/07-agents.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# scarica un installer ufficiale in un file e poi lo esegue (mai a meta' se il download si interrompe)
esegui_installer() {  # $1 nome, $2 URL https, resto: opzioni di curl
    local nome="$1" url="$2" f rc=0
    shift 2
    f="$(mktemp)"
    curl -fsSL --proto '=https' "$@" -o "$f" "$url" || { rm -f "$f"; avviso "$nome: installer download failed ($url)" "$nome: download dell'installer non riuscito ($url)"; return 0; }
    passo "Official installer of $nome ($url)" "Installer ufficiale di $nome ($url)"
    bash "$f" || rc=$?
    rm -f "$f"
    [ "$rc" -eq 0 ] || avviso "$nome: the installer ended with code $rc. Try again with: curl -fsSL $url | bash" \
                              "$nome: installer finito con il codice $rc. Riprova con: curl -fsSL $url | bash"
    return 0
}

# Copilot CLI vero (npm), non il rimando che installa VS Code in /usr/bin/copilot
copilot_vero() { ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; }

claude_code() {
    local v
    if ha claude; then
        v="$(claude --version 2>/dev/null)" || true
        ok "Claude Code already installed: $v (it updates itself)" "Claude Code gia' installato: $v (si aggiorna da solo)"
        return 0
    fi
    # every profile: on a postazione too, to ask it for help (it reads AGENTS.md of this repository)
    chiedi_sn agenti.claude "Install Claude Code?" "Installare Claude Code?" S || return 0
    esegui_installer "Claude Code" https://claude.ai/install.sh
    ha claude && ok "Claude Code: $(claude --version 2>/dev/null)"
    return 0
}

codex_cli() {
    local v
    carica_nvm || true
    if ha codex; then
        v="$(codex --version 2>/dev/null)" || true
        ok "Codex already installed: $v" "Codex gia' installato: $v"
        return 0
    fi
    # proposed on the PC that works (remoto); on a postazione the answer starts from no
    chiedi_sn agenti.codex "Install Codex CLI (OpenAI)?" "Installare Codex CLI (OpenAI)?" "$(profilo_remoto && echo S || echo N)" || return 0
    assicura_node
    passo "npm install -g @openai/codex"
    npm install -g --silent @openai/codex >/dev/null || { avviso "Codex not installed: try again with npm install -g @openai/codex" "Codex non installato: riprova con npm install -g @openai/codex"; return 0; }
    ok "Codex: $(codex --version 2>/dev/null)"
}

agy_cli() {
    local v
    if ha agy; then
        v="$(agy --version 2>/dev/null | head -1)" || true
        ok "agy (Antigravity) already installed: $v" "agy (Antigravity) gia' installato: $v"
    else
        chiedi_sn agenti.agy "Install agy (Google's Antigravity CLI)?" "Installare agy (Antigravity CLI di Google)?" "$(profilo_remoto && echo S || echo N)" || return 0
        # l'installer verifica l'hash SHA-512 del pacchetto prima di installarlo
        esegui_installer "agy (Antigravity)" https://antigravity.google/cli/install.sh --compressed
        ha agy || return 0
        ok "agy: $(agy --version 2>/dev/null | head -1)"
    fi
    # Da Ubuntu 24.04 la modalita' auto di agy non trova la sandbox (namespace utente limitati da AppArmor)
    if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ] && [ "$SUDO_OK" = 1 ]; then
        info "agy in auto mode wants user namespaces, which Ubuntu restricts: unlocking them removes a kernel" \
             "agy in modalita' auto vuole i namespace utente, che Ubuntu limita: sbloccarli toglie una difesa"
        info "defence against some exploits (as on Ubuntu 22.04 and Debian). Details in tools/agy-sandbox.sh." \
             "del kernel contro alcuni exploit (come su Ubuntu 22.04 e Debian). Dettagli in tools/agy-sandbox.sh."
        if chiedi_sn agenti.agy-sandbox "Unlock the agy sandbox (kernel.apparmor_restrict_unprivileged_userns=0)?" \
                "Sbloccare la sandbox di agy (kernel.apparmor_restrict_unprivileged_userns=0)?" N; then
            bash "$LINUX_SETUP_DIR/tools/agy-sandbox.sh"
        fi
    fi
}

copilot_cli() {
    local v
    carica_nvm || true
    if copilot_vero; then
        v="$(copilot --version 2>/dev/null | head -1)" || true
        ok "GitHub Copilot CLI already installed: $v" "GitHub Copilot CLI gia' installato: $v"
        return 0
    fi
    # an extra: asked with "no"
    chiedi_sn agenti.copilot "Install GitHub Copilot CLI?" "Installare GitHub Copilot CLI?" N || return 0
    assicura_node
    passo "npm install -g @github/copilot"
    npm install -g --silent @github/copilot >/dev/null || { avviso "Copilot CLI not installed: try again with npm install -g @github/copilot" "Copilot CLI non installato: riprova con npm install -g @github/copilot"; return 0; }
    hash -r
    ok "Copilot CLI: $(copilot --version 2>/dev/null | head -1)"
}

# ---------- impostazioni di Claude Code ----------
# imposta_claude FILTRO_JQ — modifica ~/.claude/settings.json (copia di prima accanto), solo se e' JSON valido
imposta_claude() {
    local s="$HOME/.claude/settings.json" tmp
    if [ -s "$s" ] && ! jq -e . "$s" >/dev/null 2>&1; then
        avviso "$s is not valid JSON: leaving it alone." "$s non e' JSON valido: non lo tocco."
        return 1
    fi
    mkdir -p "$HOME/.claude"
    [ -s "$s" ] && cp "$s" "$s.bak-$(date +%Y%m%d-%H%M%S)"
    tmp="$(mktemp)"
    if { [ -s "$s" ] && cat "$s" || echo '{}'; } | jq "$@" > "$tmp" && jq -e . "$tmp" >/dev/null; then
        mv "$tmp" "$s"
    else
        rm -f "$tmp"
        avviso "Claude Code setting not applied." "Impostazione di Claude Code non applicata."
        return 1
    fi
}

impostazioni_claude() {
    local s="$HOME/.claude/settings.json" dst="$HOME/.claude/statusline-command.sh" cmd altra
    ha claude || [ -d "$HOME/.claude" ] || return 0
    ha jq || { avviso "Claude Code settings: jq is needed (base section)." "Impostazioni di Claude Code: serve jq (sezione base)."; return 0; }
    info "Claude Code: chats never deleted (by default they go away after 30 days) and a status line with" \
         "Claude Code: chat mai cancellate (di serie spariscono dopo 30 giorni) e status line con modello,"
    info "the model, the context used and the 5-hour and 7-day limits." \
         "contesto usato e limiti di 5 ore e 7 giorni."
    chiedi_sn agenti.impostazioni-claude "Apply these Claude Code settings?" "Applicare queste impostazioni di Claude Code?" S || return 0
    # 73000 giorni = circa 200 anni; lo 0 non e' ammesso
    if [ "$(jq -r '.cleanupPeriodDays // empty' "$s" 2>/dev/null)" = 73000 ]; then
        ok "Claude Code: chats never deleted (already set)" "Claude Code: chat mai cancellate (gia' impostato)"
    else
        imposta_claude '.cleanupPeriodDays = 73000' \
            && ok "Claude Code: chats never deleted (cleanupPeriodDays 73000)" "Claude Code: chat mai cancellate (cleanupPeriodDays 73000)"
    fi
    copia_se_diverso "$LINUX_SETUP_DIR/tools/claude-statusline.sh" "$dst" 0755 >/dev/null
    cmd="bash $dst"
    if [ "$(jq -r '.statusLine.command // empty' "$s" 2>/dev/null)" = "$cmd" ]; then
        ok "Claude Code: status line already set" "Claude Code: status line gia' impostata"
    elif [ -n "$(jq -r '.statusLine.command // empty' "$s" 2>/dev/null)" ]; then
        altra="$(jq -r '.statusLine.command' "$s")" || true
        info "Claude Code already has another status line: leaving it ($altra)." \
             "Claude Code ha gia' un'altra status line: la lascio ($altra)."
    else
        # $c e' una variabile di jq, non della shell
        # shellcheck disable=SC2016
        imposta_claude --arg c "$cmd" '.statusLine = {type: "command", command: $c}' \
            && ok "Claude Code: status line set" "Claude Code: status line impostata"
    fi
}

# ---------- strumenti personali ----------
# Chiamata anche da setup.sh dopo gli accessi, se qui era stata rimandata.
strumenti_personali() {
    local r dir args target
    if ! ha gh || ! gh auth status >/dev/null 2>&1; then
        touch "$STATO_DIR/strumenti-rinviati"
        avviso "Personal tools: gh has no access to GitHub yet. They come after the logins (login.sh)." \
               "Strumenti personali: gh non ha ancora l'accesso a GitHub. Si fanno dopo gli accessi (login.sh)."
        da_fare "Personal tools: after ./login.sh run ./setup.sh --section agents again" \
                "Strumenti personali: dopo ./login.sh rilancia ./setup.sh --section agents"
        return 0
    fi
    rm -f "$STATO_DIR/strumenti-rinviati"
    if ! gh repo view "$GITHUB_PROPRIETARIO/${STRUMENTI_PERSONALI[0]}" >/dev/null 2>&1; then
        avviso "Cannot find the repositories of $GITHUB_PROPRIETARIO (or the gh account cannot see them): skipping the personal tools." \
               "Non trovo i repository di $GITHUB_PROPRIETARIO (o l'account di gh non li vede): salto gli strumenti personali."
        info "With a second account: gh auth login, then gh auth switch, and run the section again." \
             "Con un secondo account: gh auth login, poi gh auth switch, e rilancia la sezione."
        return 0
    fi
    mkdir -p "$CARTELLA_CODICE"
    for r in "${STRUMENTI_PERSONALI[@]}"; do
        dir="$CARTELLA_CODICE/$r"
        args=()
        if [ -d "$dir/.git" ]; then
            if [ -z "$(git -C "$dir" status --porcelain 2>/dev/null)" ]; then
                git -C "$dir" pull --ff-only -q \
                    || avviso "$r: git pull failed, keeping the version already there" "$r: git pull non riuscito, resta la versione che c'e'"
            else
                info "$r: there are local changes in $dir, not updating" "$r: ci sono modifiche locali in $dir, non aggiorno"
            fi
        else
            passo "gh repo clone $GITHUB_PROPRIETARIO/$r"
            gh repo clone "$GITHUB_PROPRIETARIO/$r" "$dir" -- -q || { avviso "$r: clone failed" "$r: clone non riuscito"; continue; }
        fi
        case "$r" in
            agents-account-switcher)
                target="$HOME/.local/bin/claude-account"
                if { [ -e "$target" ] || [ -L "$target" ]; } && [ "$(readlink "$target" 2>/dev/null)" != "$dir/src/claude_account.py" ]; then
                    args=(--replace)
                fi ;;
            agents-codex-autoresume)
                ha codex || { info "$r: needs Codex, skipping" "$r: serve Codex, salto"; continue; } ;;
        esac
        [ -f "$dir/install.sh" ] || { avviso "$r: install.sh is missing" "$r: manca install.sh"; continue; }
        passo "$r: install.sh ${args[*]:-}"
        (cd "$dir" && bash ./install.sh ${args[@]+"${args[@]}"}) || avviso "$r: install.sh failed" "$r: install.sh non riuscito"
    done
    annota "✅ agents: personal tools of $GITHUB_PROPRIETARIO in $CARTELLA_CODICE" \
           "✅ agenti: strumenti personali di $GITHUB_PROPRIETARIO in $CARTELLA_CODICE"
}

# Which personal tools: a list to tick (agenti.personali.<item>). claude-account ticked only with Claude,
# codex-autoresume only with Codex, chatport unticked (an extra). A list given with PERSONAL_TOOLS wins.
scegli_strumenti_personali() {
    local voci=() scelti=() v r
    [ -z "${PERSONAL_TOOLS:-}" ] || return 0
    voci+=("bridge|Telegram/Discord bridge (talk to the agents from the phone)|bridge Telegram/Discord (parlare con gli agent dal telefono)|$(predef_voce agenti.personali "$([ -d "$CARTELLA_CODICE/agents-telegram-discord-bridge" ] && echo 1 || echo 0)" 0 S)")
    voci+=("claude-account|claude-account (several Claude subscriptions)|claude-account (piu' abbonamenti Claude)|$(predef_voce agenti.personali "$([ -d "$CARTELLA_CODICE/agents-account-switcher" ] && echo 1 || echo 0)" 0 "$(ha claude && echo S || echo N)")")
    voci+=("chat-search|chat search (the PR provenance rule uses it)|ricerca nelle chat (la usa la regola della provenienza nelle PR)|$(predef_voce agenti.personali "$([ -d "$CARTELLA_CODICE/agents-chat-search" ] && echo 1 || echo 0)" 0 S)")
    voci+=("codex-autoresume|codex-autoresume (Codex resumes by itself after the limit)|codex-autoresume (Codex riparte da solo dopo il limite)|$(predef_voce agenti.personali "$([ -d "$CARTELLA_CODICE/agents-codex-autoresume" ] && echo 1 || echo 0)" 0 "$(ha codex && echo S || echo N)")")
    voci+=("chat-port|chatport (move, cut, convert chats between PCs and agents)|chatport (sposta, taglia, converte le chat tra PC e agent)|$(predef_voce - "$([ -d "$CARTELLA_CODICE/agents-chat-port" ] && echo 1 || echo 0)" 0 N)")
    chiedi_lista agenti.personali "Personal tools: which ones?" "Strumenti personali: quali?" "${voci[@]}"
    for v in "${LISTA_SI[@]}"; do
        case "$v" in
            bridge) r=agents-telegram-discord-bridge ;; claude-account) r=agents-account-switcher ;;
            chat-search) r=agents-chat-search ;; codex-autoresume) r=agents-codex-autoresume ;;
            chat-port) r=agents-chat-port ;; *) continue ;;
        esac
        scelti+=("$r")
    done
    STRUMENTI_PERSONALI=(${scelti[@]+"${scelti[@]}"})
}

sezione_agents() {
    assicura_local_bin_nel_path
    claude_code
    codex_cli
    agy_cli
    copilot_cli
    impostazioni_claude
    info "Personal tools: repositories of $GITHUB_PROPRIETARIO (Telegram/Discord bridge, Claude account" \
         "Strumenti personali: repository di $GITHUB_PROPRIETARIO (bridge Telegram/Discord, cambio account"
    info "switch, automatic Codex resume, chatport, chat search), in $CARTELLA_CODICE." \
         "di Claude, ripresa automatica di Codex, chatport, ricerca nelle chat), in $CARTELLA_CODICE."
    if chiedi_sn agenti.personali "Install the personal tools of $GITHUB_PROPRIETARIO?" \
            "Installare gli strumenti personali di $GITHUB_PROPRIETARIO?" "$(profilo_remoto && echo S || echo N)"; then
        scegli_strumenti_personali
        [ "${#STRUMENTI_PERSONALI[@]}" -eq 0 ] || strumenti_personali
    fi
    annota "✅ $(t agents agenti): claude $(si_no "$(ha claude && echo si)"), codex $(si_no "$(ha codex && echo si)"), agy $(si_no "$(ha agy && echo si)"), copilot $(si_no "$(copilot_vero && echo si)")"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_agents "$@"
fi
