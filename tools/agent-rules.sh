#!/bin/bash
# agent-rules.sh — Short global rules for every coding agent on this PC (Claude Code, Codex, agy).
# Rules: English for scripts and agent files; sudo through tmux; provenance lines in pull requests.
# Writes the same block, between <!-- agent-rules:start/end --> markers, into:
#   ~/.claude/CLAUDE.md   (Claude Code)
#   ~/.codex/AGENTS.md    (Codex)
#   ~/.gemini/GEMINI.md   (agy / Antigravity CLI)
# Only for the agents present on this PC. Idempotent: re-running updates the block in place and leaves
# the rest of each file alone. Run at the end of setup.sh and by update.sh. Same block as my_config_ubuntu/def/agent_rules.sh.
# Keep the rules few and short: they are loaded into every session's context.
#
# USAGE:  ./tools/agent-rules.sh            write or update the block
#         ./tools/agent-rules.sh --remove   take the block out of every file
set -euo pipefail

# the backticks are Markdown for the agents, not command substitution
# shellcheck disable=SC2016
BLOCK='<!-- agent-rules:start -->
## Global rules
- Write scripts, commands, file names, code comments and agent files (AGENTS.md, CLAUDE.md) in English. Reply to the user in their language.
- sudo: you have no terminal for the password, so never ask for it in chat and never use `sudo -S` or askpass. Run the command in a new tmux window (`tmux new-window -t <session>: -n <name> "sudo ... 2>&1 | tee <log>; read"`), tell the user the window name so they type the password there, and read the log afterwards, not the pane. Outside tmux, give the user the command to run.
- Pull requests you open end with two provenance lines:
  `**Provenance** — <Claude Code|Codex|agy> <version> · <model>, effort <level> · account <label> · <hostname> · <date -Is>`
  `chat «<title>» <full session id> · workspace <absolute path> · resume: cd <workspace> && <claude --resume|codex resume|agy --resume> <id>`
  Session id: `$CLAUDE_CODE_SESSION_ID`, `$CODEX_THREAD_ID` or `$ANTIGRAVITY_CONVERSATION_ID` (if unset: `agent-chat-search current -s <claude|codex|agy> --json`); title: from `agent-chat-search list -a --json`, else leave it out; Claude effort: `$CLAUDE_EFFORT`. Account is a label, never an email: `$CLAUDE_ACCOUNT` (set by claude-account), else `orgName` and `subscriptionType` from `claude auth status`; Codex: `codex login status`; agy: leave it out. On a public repo (`gh repo view --json visibility`) keep only toolchain, version, model, date, session id and the resume command without the `cd <workspace>` part.
<!-- agent-rules:end -->'

REMOVE=0
[ "${1:-}" = "--remove" ] && REMOVE=1

targets=()
{ [ -d "$HOME/.claude" ] || command -v claude >/dev/null 2>&1; } && targets+=("$HOME/.claude/CLAUDE.md")
{ [ -d "$HOME/.codex" ] || command -v codex >/dev/null 2>&1; } && targets+=("$HOME/.codex/AGENTS.md")
{ [ -d "$HOME/.gemini" ] || command -v agy >/dev/null 2>&1; } && targets+=("$HOME/.gemini/GEMINI.md")
[ "${#targets[@]}" -gt 0 ] || { echo "ℹ️ No agents found: no global rules written."; exit 0; }

for f in "${targets[@]}"; do
    [ "$REMOVE" -eq 1 ] && [ ! -f "$f" ] && continue
    mkdir -p "$(dirname "$f")"
    touch "$f"
    result="$(BLOCK="$BLOCK" REMOVE="$REMOVE" python3 -I - "$f" <<'PY'
import os, re, sys
path = sys.argv[1]
old = open(path).read()
block = os.environ["BLOCK"]
pattern = re.compile(r"<!-- agent-rules:start -->.*?<!-- agent-rules:end -->", re.S)
if os.environ["REMOVE"] == "1":
    new = re.sub(r"\n{3,}", "\n\n", pattern.sub("", old)).strip("\n")
    new = new + "\n" if new else ""
elif pattern.search(old):
    new = pattern.sub(lambda _: block, old, count=1)
else:
    new = (old.rstrip("\n") + "\n\n" if old.strip() else "") + block + "\n"
if new == old:
    print("unchanged")
else:
    open(path, "w").write(new)
    print("removed" if os.environ["REMOVE"] == "1" else "written")
PY
)"
    case "$result" in
        unchanged) echo "✅ Agent rules already up to date: $f" ;;
        written)   echo "✅ Agent rules written: $f" ;;
        removed)   echo "🗑️  Agent rules removed: $f" ;;
    esac
done
