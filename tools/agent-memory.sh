#!/bin/bash
# agent-memory.sh — difese di memoria per gli agent da terminale (Claude Code, Codex). Tutto nella
#                     home, NIENTE sudo.
#
# PROBLEMA: un subagent lancia una suite di test intera (10 worker da 1-1,5 GB in 30 secondi): swap
#   piena, minuti di PC bloccato, il kernel chiude browser ed editor. Serve un livello della macchina che
#   valga per qualunque progetto e worktree.
#
# COSA FA (idempotente):
#   1. ~/.claude/settings.json → env.CLAUDE_CODE_TOOL_MEMORY_LIMIT = RAM − reserve for the PC, reserve =
#      a quarter of the RAM, at least 5 GB; never below half the RAM, so that small PCs get a cap that
#      can actually trigger (4 GB → 2G, 8 GB → 4G, 16 GB → 11G, 32 GB → 24G, 64 GB → 48G); by hand:
#      PC_RESERVE_GB=<GB> ./agent-memory.sh. E env.CLAUDE_CODE_TOOL_MEMORY_CGROUP_EXCLUDE = all-new.
#      E' un tetto (cgroup memory.max) PER SESSIONE sui comandi Bash/Monitor di Claude Code: una corsa
#      fuori controllo resta nella sua sessione e il kernel chiude il processo piu' grosso DI QUELLA
#      sessione, mai il desktop ne' claude. "all-new" lascia fuori MCP, hook e agent figli.
#      ⚠️ Vale dal prossimo avvio di claude: le sessioni aperte lo prendono quando le riapri.
#   2. ~/.claude/hooks/memguard.sh come hook PreToolUse(Bash): prima di un comando pesante (jest,
#      vitest, yarn/npm/pnpm test|build|dev, tsc, next build) reads MemAvailable; below 512 MB it DENIES
#      it, explaining to the agent what to do, below 2 GB it lets it run with a warning, otherwise it
#      stays silent. On a PC with less than 8 GB the thresholds scale down (RAM/8 and RAM/4).
#      L'hook viene provato (bash -n + prove) PRIMA di essere registrato: un hook rotto bloccherebbe
#      ogni comando Bash di ogni sessione.
#   3. ~/.codex/AGENTS.md: stessa disciplina sui test per Codex (tra marcatori, si aggiorna).
#
# USO:  ./agent-memory.sh          applica
#       ./agent-memory.sh --check  solo stato, non modifica niente
# ROLLBACK: ripristina ~/.claude/settings.json.bak-<data> (creato a ogni modifica) oppure togli le
#   chiavi env.CLAUDE_CODE_TOOL_MEMORY_* e l'hook memguard; rm ~/.claude/hooks/memguard.sh; togli il
#   blocco <!-- memguard:start --> ... <!-- memguard:end --> da ~/.codex/AGENTS.md.

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

SETTINGS="$HOME/.claude/settings.json"
HOOK_DIR="$HOME/.claude/hooks"
HOOK="$HOOK_DIR/memguard.sh"
CODEX_AGENTS="$HOME/.codex/AGENTS.md"

command -v jq >/dev/null 2>&1 || { echo "❌ $(t "jq is missing" "manca jq") (sudo apt install jq)"; exit 1; }

MEM_TOTAL_KB=$(awk '/^MemTotal:/{print $2}' /proc/meminfo)
RAM_GB=$(( (MEM_TOTAL_KB + 1048575) / 1048576 ))   # per eccesso: MemTotal e' sempre un po' sotto la RAM
RESERVE_GB="${PC_RESERVE_GB:-$(( RAM_GB / 4 ))}"; [ "$RESERVE_GB" -lt 5 ] && RESERVE_GB=5
CAP_GB=$(( RAM_GB - RESERVE_GB ))
# Small PCs: RAM minus 5 GB is little or nothing, and a cap above the RAM never triggers. Half the RAM
# keeps runaway tests inside the session and leaves the rest to the desktop (4 GB → 2G, 8 GB → 4G).
[ -z "${PC_RESERVE_GB:-}" ] && [ "$CAP_GB" -lt $(( RAM_GB / 2 )) ] && CAP_GB=$(( RAM_GB / 2 ))
[ "$CAP_GB" -lt 1 ] && CAP_GB=1
CAP="${CAP_GB}G"

HOOK_CONTENT=$(cat <<'HOOK_EOF'
#!/bin/bash
# memguard.sh — hook PreToolUse(Bash) di Claude Code, scritto da agents-pc-setup/tools/agent-memory.sh.
# Ferma i comandi pesanti quando la macchina e' senza memoria, cosi' il kernel non deve chiudere niente.
# Input: JSON su stdin (tool_input.command). Output: JSON solo quando serve; niente = via libera.
# Thresholds: MEMGUARD_HARD_MB (deny, default 512), MEMGUARD_SOFT_MB (warn, default 2048); on a PC with
# less than 8 GB they default to RAM/8 and RAM/4, otherwise a 4 GB PC would get a warning every time.
# Prova: echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_HARD_MB=512 MEMGUARD_SOFT_MB=2048 MEMGUARD_FAKE_AVAIL_MB=300 ~/.claude/hooks/memguard.sh
# Qualunque errore interno = via libera (exit 0): un hook rotto NON deve bloccare il lavoro.
set -u
trap 'exit 0' ERR
total_mb=$(awk '/^MemTotal:/{print int($2/1024)}' /proc/meminfo 2>/dev/null)
case "$total_mb" in ''|*[!0-9]*) total_mb=16384 ;; esac
hard_default=$(( total_mb / 8 )); [ "$hard_default" -gt 512 ] && hard_default=512
soft_default=$(( total_mb / 4 )); [ "$soft_default" -gt 2048 ] && soft_default=2048
HARD_MB=${MEMGUARD_HARD_MB:-$hard_default}
SOFT_MB=${MEMGUARD_SOFT_MB:-$soft_default}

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
    reason="memguard: only ${avail} MB of RAM available (threshold ${HARD_MB} MB): heavy command BLOCKED so as not to run out of memory. Wait for the running work to finish, close the processes you do not need, or run only the tests related to your changes (one file at a time). Check again with: grep MemAvailable /proc/meminfo"
    jq -cn --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
    exit 0
fi
if [ "$avail" -lt "$SOFT_MB" ]; then
    ctx="memguard: ${avail} MB of RAM available (below ${SOFT_MB} MB). The command runs, but it will be slow. If you can, run only the tests related to your changes."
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
        echo "🗂️  $(t Copy Copia): $b"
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
        echo "✅ settings.json: $(t "per-session cap already at" "tetto per sessione gia' a") $CAP (exclude=all-new)"
        return
    fi
    if [ -f "$SETTINGS" ] && ! jq -e . "$SETTINGS" >/dev/null 2>&1; then
        echo "❌ $SETTINGS $(t "is not valid JSON: leaving it alone." "non e' JSON valido: non lo tocco.")"
        exit 1
    fi
    backup_settings_once
    echo "⚙️  settings.json: CLAUDE_CODE_TOOL_MEMORY_LIMIT=$CAP, CGROUP_EXCLUDE=all-new"
    write_settings ".env = ((.env // {}) + {CLAUDE_CODE_TOOL_MEMORY_LIMIT: \"$CAP\", CLAUDE_CODE_TOOL_MEMORY_CGROUP_EXCLUDE: \"all-new\"})"
}

ensure_hook_script() {
    mkdir -p "$HOOK_DIR"
    if [ -f "$HOOK" ] && [ "$(cat "$HOOK")" = "$HOOK_CONTENT" ]; then
        echo "✅ $(t "hook already there" "hook gia' presente"): $HOOK"
    else
        echo "⚙️  $(t Writing Scrivo) $HOOK"
        printf '%s\n' "$HOOK_CONTENT" > "$HOOK"
    fi
    chmod 755 "$HOOK"
    bash -n "$HOOK" || { echo "❌ $HOOK $(t "has syntax errors: NOT registering it." "ha errori di sintassi: NON lo registro.")"; exit 1; }
}

selftest_hook() {
    local out
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_HARD_MB=512 MEMGUARD_SOFT_MB=2048 MEMGUARD_FAKE_AVAIL_MB=300 "$HOOK")
    echo "$out" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null || { echo "❌ $(t "hook test: expected deny at 300 MB" "prova dell'hook: atteso deny a 300 MB")"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_HARD_MB=512 MEMGUARD_SOFT_MB=2048 MEMGUARD_FAKE_AVAIL_MB=1500 "$HOOK")
    echo "$out" | jq -e '.hookSpecificOutput.additionalContext and (.hookSpecificOutput.permissionDecision == null)' >/dev/null || { echo "❌ $(t "hook test: expected a warning at 1500 MB" "prova dell'hook: atteso avviso a 1500 MB")"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"yarn test"}}' | MEMGUARD_HARD_MB=512 MEMGUARD_SOFT_MB=2048 MEMGUARD_FAKE_AVAIL_MB=8000 "$HOOK")
    [ -z "$out" ] || { echo "❌ $(t "hook test: expected silence at 8000 MB" "prova dell'hook: atteso silenzio a 8000 MB")"; return 1; }
    out=$(echo '{"tool_name":"Bash","tool_input":{"command":"ls -la && git status"}}' | MEMGUARD_HARD_MB=512 MEMGUARD_SOFT_MB=2048 MEMGUARD_FAKE_AVAIL_MB=100 "$HOOK")
    [ -z "$out" ] || { echo "❌ $(t "hook test: a light command must not produce output" "prova dell'hook: un comando leggero non deve produrre output")"; return 1; }
    out=$(echo 'non-json' | "$HOOK")
    [ -z "$out" ] || { echo "❌ $(t "hook test: non-JSON input must stay silent" "prova dell'hook: input non JSON deve tacere")"; return 1; }
    echo "✅ $(t "hook tests: denies/warns/stays silent as expected" "prove dell'hook: nega/avvisa/tace come previsto")"
}

ensure_hook_registered() {
    if settings_hook_ok; then
        echo "✅ $(t "hook already registered in settings.json" "hook gia' registrato in settings.json") (PreToolUse/Bash)"
        return
    fi
    backup_settings_once
    echo "⚙️  $(t "Registering the PreToolUse(Bash) hook in settings.json" "Registro l'hook PreToolUse(Bash) in settings.json")"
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
            echo "✅ ~/.codex/AGENTS.md: $(t "memguard block already up to date" "blocco memguard gia' aggiornato")"
            return
        fi
        echo "⚙️  ~/.codex/AGENTS.md: $(t "updating the memguard block" "aggiorno il blocco memguard")"
        python3 - "$CODEX_AGENTS" "$CODEX_BLOCK" <<'PY'
import re, sys
p, block = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(r'<!-- memguard:start -->.*?<!-- memguard:end -->', lambda _: block, s, count=1, flags=re.S)
open(p, 'w').write(s)
PY
        return
    fi
    echo "⚙️  ~/.codex/AGENTS.md: $(t "adding the memguard block" "aggiungo il blocco memguard")"
    local sep=""
    [ -s "$CODEX_AGENTS" ] && sep=$'\n'
    printf '%s%s\n' "$sep" "$CODEX_BLOCK" >> "$CODEX_AGENTS"
}

print_summary() {
    echo "------------------------------------------------"
    echo "📋 $(t "MEMORY DEFENCES FOR THE AGENTS" "DIFESE DI MEMORIA PER GLI AGENT")"
    echo "------------------------------------------------"
    echo "$(t "Machine: RAM ${RAM_GB} GB, MemAvailable now" "Macchina: RAM ${RAM_GB} GB, MemAvailable ora") $(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo) MB"
    echo "Claude Code: $(claude --version 2>/dev/null || t 'not found' 'non trovato')"
    if [ -f "$SETTINGS" ]; then
        jq -r '.env // {} | to_entries[] | select(.key | startswith("CLAUDE_CODE_TOOL_MEMORY")) | "  \(.key)=\(.value)"' "$SETTINGS" 2>/dev/null || true
        echo "$(t "memguard hook registered" "hook memguard registrato"): $(settings_hook_ok && t yes si || echo NO)"
    else
        echo "settings.json: $(t missing assente)"
    fi
    echo "$(t "per-session cap expected on this PC" "tetto per sessione atteso su questo PC"): $CAP"
    echo "Codex AGENTS.md: $(if grep -q 'memguard:start' "$CODEX_AGENTS" 2>/dev/null; then t 'block present' 'blocco presente'; else t missing assente; fi)"
    echo "$(t "Open claude sessions (they get the cap only when you reopen them)" "Sessioni claude aperte (prendono il tetto solo quando le riapri)"): $(pgrep -xc claude || true)"
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    print_summary
    exit 0
fi

echo "🛠️ $(t "Memory defences for the agents (no sudo)..." "Difese di memoria per gli agent (senza sudo)...")"
ensure_settings_env
ensure_hook_script
selftest_hook
ensure_hook_registered
ensure_codex_agents
print_summary
echo "✅ $(t "Done. Reopen the open claude sessions to apply the cap." "Fatto. Riapri le sessioni claude aperte per applicare il tetto.")"
