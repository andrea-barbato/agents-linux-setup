#!/bin/bash
# memoria-agenti.sh — difese di memoria per gli agent da terminale (Claude Code, Codex). Tutto nella
#                     home, NIENTE sudo.
#
# PROBLEMA: un subagent lancia una suite di test intera (10 worker da 1-1,5 GB in 30 secondi): swap
#   piena, minuti di PC bloccato, il kernel chiude browser ed editor. Serve un livello della macchina che
#   valga per qualunque progetto e worktree.
#
# COSA FA (idempotente):
#   1. ~/.claude/settings.json → env.CLAUDE_CODE_TOOL_MEMORY_LIMIT = max(6G, RAM − riserva del PC),
#      riserva = un quarto della RAM, minimo 5 GB (16 GB → 11G, 32 GB → 24G, 64 GB → 48G); a mano:
#      PC_RESERVE_GB=<GB> ./memoria-agenti.sh. E env.CLAUDE_CODE_TOOL_MEMORY_CGROUP_EXCLUDE = all-new.
#      E' un tetto (cgroup memory.max) PER SESSIONE sui comandi Bash/Monitor di Claude Code: una corsa
#      fuori controllo resta nella sua sessione e il kernel chiude il processo piu' grosso DI QUELLA
#      sessione, mai il desktop ne' claude. "all-new" lascia fuori MCP, hook e agent figli.
#      ⚠️ Vale dal prossimo avvio di claude: le sessioni aperte lo prendono quando le riapri.
#   2. ~/.claude/hooks/memguard.sh come hook PreToolUse(Bash): prima di un comando pesante (jest,
#      vitest, yarn/npm/pnpm test|build|dev, tsc, next build) legge MemAvailable; sotto 512 MB lo NEGA
#      spiegando all'agent cosa fare, sotto 2 GB lo lascia passare con un avviso, altrimenti tace.
#      L'hook viene provato (bash -n + prove) PRIMA di essere registrato: un hook rotto bloccherebbe
#      ogni comando Bash di ogni sessione.
#   3. ~/.codex/AGENTS.md: stessa disciplina sui test per Codex (tra marcatori, si aggiorna).
#
# USO:  ./memoria-agenti.sh          applica
#       ./memoria-agenti.sh --check  solo stato, non modifica niente
# ROLLBACK: ripristina ~/.claude/settings.json.bak-<data> (creato a ogni modifica) oppure togli le
#   chiavi env.CLAUDE_CODE_TOOL_MEMORY_* e l'hook memguard; rm ~/.claude/hooks/memguard.sh; togli il
#   blocco <!-- memguard:start --> ... <!-- memguard:end --> da ~/.codex/AGENTS.md.
set -euo pipefail

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

SETTINGS="$HOME/.claude/settings.json"
HOOK_DIR="$HOME/.claude/hooks"
HOOK="$HOOK_DIR/memguard.sh"
CODEX_AGENTS="$HOME/.codex/AGENTS.md"

command -v jq >/dev/null 2>&1 || { echo "❌ manca jq (sudo apt install jq)"; exit 1; }

MEM_TOTAL_KB=$(awk '/^MemTotal:/{print $2}' /proc/meminfo)
RAM_GB=$(( (MEM_TOTAL_KB + 1048575) / 1048576 ))   # per eccesso: MemTotal e' sempre un po' sotto la RAM
RESERVE_GB="${PC_RESERVE_GB:-$(( RAM_GB / 4 ))}"; [ "$RESERVE_GB" -lt 5 ] && RESERVE_GB=5
CAP_GB=$(( RAM_GB - RESERVE_GB )); [ "$CAP_GB" -lt 6 ] && CAP_GB=6
CAP="${CAP_GB}G"

HOOK_CONTENT=$(cat <<'HOOK_EOF'
#!/bin/bash
# memguard.sh — hook PreToolUse(Bash) di Claude Code, scritto da agents-linux-setup/strumenti/memoria-agenti.sh.
# Ferma i comandi pesanti quando la macchina e' senza memoria, cosi' il kernel non deve chiudere niente.
# Input: JSON su stdin (tool_input.command). Output: JSON solo quando serve; niente = via libera.
# Soglie: MEMGUARD_HARD_MB (nega, predefinita 512), MEMGUARD_SOFT_MB (avvisa, predefinita 2048).
# Prova: echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_FAKE_AVAIL_MB=300 ~/.claude/hooks/memguard.sh
# Qualunque errore interno = via libera (exit 0): un hook rotto NON deve bloccare il lavoro.
set -u
trap 'exit 0' ERR
HARD_MB=${MEMGUARD_HARD_MB:-512}
SOFT_MB=${MEMGUARD_SOFT_MB:-2048}

command -v jq >/dev/null 2>&1 || exit 0
input=$(cat) || exit 0
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
[ -n "$cmd" ] || exit 0

HEAVY='(^|[^[:alnum:]_./-])(jest|vitest|yarn (test|build|dev)|npm (test|run (test|build|dev))|pnpm (test|build|dev)|npx (tsc|jest|vitest)|tsc( |$)|next (build|dev))'
printf '%s' "$cmd" | grep -Eq "$HEAVY" || exit 0

if [ -n "${MEMGUARD_FAKE_AVAIL_MB:-}" ]; then
    avail=$MEMGUARD_FAKE_AVAIL_MB
else
    avail=$(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo 2>/dev/null)
fi
case "$avail" in ''|*[!0-9]*) exit 0 ;; esac

if [ "$avail" -lt "$HARD_MB" ]; then
    reason="memguard: solo ${avail} MB di RAM disponibili (soglia ${HARD_MB} MB): comando pesante BLOCCATO per non esaurire la memoria. Aspetta che finisca il lavoro in corso, chiudi i processi che non servono, oppure esegui solo i test collegati alle modifiche (un file alla volta). Ricontrolla con: grep MemAvailable /proc/meminfo"
    jq -cn --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
    exit 0
fi
if [ "$avail" -lt "$SOFT_MB" ]; then
    ctx="memguard: ${avail} MB di RAM disponibili (sotto ${SOFT_MB} MB). Il comando parte, ma sara' lento. Se puoi, esegui solo i test collegati alle modifiche."
    jq -cn --arg c "$ctx" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c},systemMessage:$c}'
    exit 0
fi
exit 0
HOOK_EOF
)

settings_env_ok() {
    [ -f "$SETTINGS" ] && jq -e --arg cap "$CAP" \
        '.env.CLAUDE_CODE_TOOL_MEMORY_LIMIT == $cap and .env.CLAUDE_CODE_TOOL_MEMORY_CGROUP_EXCLUDE == "all-new"' \
        "$SETTINGS" >/dev/null 2>&1
}

settings_hook_ok() {
    [ -f "$SETTINGS" ] && jq -e --arg hook "$HOOK" \
        '[.hooks.PreToolUse[]?.hooks[]? | select(.command == $hook)] | length > 0' "$SETTINGS" >/dev/null 2>&1
}

BACKUP_DONE=0
backup_settings_once() {
    local b
    [ "$BACKUP_DONE" -eq 1 ] && return
    if [ -f "$SETTINGS" ]; then
        b="$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
        cp "$SETTINGS" "$b"
        echo "🗂️  Copia: $b"
    fi
    BACKUP_DONE=1
}

write_settings() {  # $1 = filtro jq; riscrive settings.json in modo atomico, controllando il JSON
    local tmp
    tmp=$(mktemp)
    if [ -f "$SETTINGS" ]; then
        jq "$1" "$SETTINGS" > "$tmp"
    else
        mkdir -p "$(dirname "$SETTINGS")"
        echo '{}' | jq "$1" > "$tmp"
    fi
    jq -e . "$tmp" >/dev/null
    mv "$tmp" "$SETTINGS"
}

ensure_settings_env() {
    if settings_env_ok; then
        echo "✅ settings.json: tetto per sessione gia' a $CAP (exclude=all-new)"
        return
    fi
    if [ -f "$SETTINGS" ] && ! jq -e . "$SETTINGS" >/dev/null 2>&1; then
        echo "❌ $SETTINGS non e' JSON valido: non lo tocco."
        exit 1
    fi
    backup_settings_once
    echo "⚙️  settings.json: CLAUDE_CODE_TOOL_MEMORY_LIMIT=$CAP, CGROUP_EXCLUDE=all-new"
    write_settings ".env = ((.env // {}) + {CLAUDE_CODE_TOOL_MEMORY_LIMIT: \"$CAP\", CLAUDE_CODE_TOOL_MEMORY_CGROUP_EXCLUDE: \"all-new\"})"
}

ensure_hook_script() {
    mkdir -p "$HOOK_DIR"
    if [ -f "$HOOK" ] && [ "$(cat "$HOOK")" = "$HOOK_CONTENT" ]; then
        echo "✅ hook gia' presente: $HOOK"
    else
        echo "⚙️  Scrivo $HOOK"
        printf '%s\n' "$HOOK_CONTENT" > "$HOOK"
    fi
    chmod 755 "$HOOK"
    bash -n "$HOOK" || { echo "❌ $HOOK ha errori di sintassi: NON lo registro."; exit 1; }
}

selftest_hook() {
    local out
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_FAKE_AVAIL_MB=300 "$HOOK")
    echo "$out" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null || { echo "❌ prova dell'hook: atteso deny a 300 MB"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_FAKE_AVAIL_MB=1500 "$HOOK")
    echo "$out" | jq -e '.hookSpecificOutput.additionalContext and (.hookSpecificOutput.permissionDecision == null)' >/dev/null || { echo "❌ prova dell'hook: atteso avviso a 1500 MB"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_FAKE_AVAIL_MB=8000 "$HOOK")
    [ -z "$out" ] || { echo "❌ prova dell'hook: atteso silenzio a 8000 MB"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"ls -la && git status"}}' | MEMGUARD_FAKE_AVAIL_MB=100 "$HOOK")
    [ -z "$out" ] || { echo "❌ prova dell'hook: un comando leggero non deve produrre output"; return 1; }
    out=$(echo 'non-json' | "$HOOK")
    [ -z "$out" ] || { echo "❌ prova dell'hook: input non JSON deve tacere"; return 1; }
    echo "✅ prove dell'hook: nega/avvisa/tace come previsto"
}

ensure_hook_registered() {
    if settings_hook_ok; then
        echo "✅ hook gia' registrato in settings.json (PreToolUse/Bash)"
        return
    fi
    backup_settings_once
    echo "⚙️  Registro l'hook PreToolUse(Bash) in settings.json"
    write_settings ".hooks = (.hooks // {}) | .hooks.PreToolUse = ((.hooks.PreToolUse // []) + [{matcher: \"Bash\", hooks: [{type: \"command\", command: \"$HOOK\", timeout: 5}]}])"
}

CODEX_BLOCK=$(cat <<'CODEX_EOF'
<!-- memguard:start -->
## Memory discipline for test suites (RAM shared with browsers and other agents)

- While iterating, run only the tests related to your changes (one file or the changed files).
  Never the full suite at every step.
- Run the full suite **once**, as the final gate, in the foreground. Do not start other heavy jobs
  (builds, type checks, dev servers) while it runs, and never run suites in parallel across checkouts.
- If the project sizes test workers on available memory, respect it; otherwise cap workers explicitly
  (for example `--maxWorkers=2`) when `MemAvailable` in /proc/meminfo is below 4 GB.
<!-- memguard:end -->
CODEX_EOF
)

ensure_codex_agents() {
    local current
    mkdir -p "$(dirname "$CODEX_AGENTS")"
    if [ -f "$CODEX_AGENTS" ] && grep -q '<!-- memguard:start -->' "$CODEX_AGENTS"; then
        current=$(sed -n '/<!-- memguard:start -->/,/<!-- memguard:end -->/p' "$CODEX_AGENTS")
        if [ "$current" = "$CODEX_BLOCK" ]; then
            echo "✅ ~/.codex/AGENTS.md: blocco memguard gia' aggiornato"
            return
        fi
        echo "⚙️  ~/.codex/AGENTS.md: aggiorno il blocco memguard"
        python3 - "$CODEX_AGENTS" "$CODEX_BLOCK" <<'PY'
import re, sys
p, block = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(r'<!-- memguard:start -->.*?<!-- memguard:end -->', lambda _: block, s, count=1, flags=re.S)
open(p, 'w').write(s)
PY
        return
    fi
    echo "⚙️  ~/.codex/AGENTS.md: aggiungo il blocco memguard"
    local sep=""
    [ -s "$CODEX_AGENTS" ] && sep=$'\n'
    printf '%s%s\n' "$sep" "$CODEX_BLOCK" >> "$CODEX_AGENTS"
}

print_summary() {
    echo "------------------------------------------------"
    echo "📋 DIFESE DI MEMORIA PER GLI AGENT"
    echo "------------------------------------------------"
    echo "Macchina: RAM ${RAM_GB} GB, MemAvailable ora $(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo) MB"
    echo "Claude Code: $(claude --version 2>/dev/null || echo 'non trovato')"
    if [ -f "$SETTINGS" ]; then
        jq -r '.env // {} | to_entries[] | select(.key | startswith("CLAUDE_CODE_TOOL_MEMORY")) | "  \(.key)=\(.value)"' "$SETTINGS" 2>/dev/null || true
        echo "hook memguard registrato: $(settings_hook_ok && echo si || echo NO)"
    else
        echo "settings.json: assente"
    fi
    echo "tetto per sessione atteso su questo PC: $CAP"
    echo "Codex AGENTS.md: $(grep -q 'memguard:start' "$CODEX_AGENTS" 2>/dev/null && echo 'blocco presente' || echo 'assente')"
    echo "Sessioni claude aperte (prendono il tetto solo quando le riapri): $(pgrep -xc claude || true)"
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    print_summary
    exit 0
fi

echo "🛠️ Difese di memoria per gli agent (senza sudo)..."
ensure_settings_env
ensure_hook_script
selftest_hook
ensure_hook_registered
ensure_codex_agents
print_summary
echo "✅ Fatto. Riapri le sessioni claude aperte per applicare il tetto."
