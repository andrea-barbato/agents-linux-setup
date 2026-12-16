#!/bin/bash
# private-dirs.sh — cartelle PRIVATE: nessuna sessione di Claude Code (ne' i suoi subagent) le legge,
#                       le modifica o guarda i pannelli tmux aperti li'. Tutto nella home, NIENTE sudo.
#
# Elenco: ~/.claude/private-dirs.txt (una cartella per riga, ~ ammesso, # = commento). Per ognuna sono
# off-limits:
#   - i file dentro (Read, Edit, Write, Glob, Grep) e le ricerche che la attraverserebbero (Grep o
#     Glob ** da una cartella che la contiene);
#   - i comandi Bash/Monitor che la nominano, anche col solo nome ("cd segreti", "ls segreti/"; non
#     "prova-segreti" ne' gli URL), quelli che la attraverserebbero (find, du, grep -r, rg, tree, rsync,
#     tar, ... da una cartella che la contiene) e quelli che leggono o pilotano i suoi pannelli tmux
#     (capture-pane, send-keys, attach, ... su un pannello aperto li' o su una sessione col suo nome);
#   - le chat di Claude Code nate li' (~/.claude/projects/<cartella>) e l'archivio dei pannelli di
#     tmux-resurrect (~/.tmux/resurrect, contiene il testo di TUTTI i pannelli);
#   - tutto, in una sessione aperta dentro una di loro.
# Lo fa l'hook ~/.claude/hooks/private-dirs.py (PreToolUse, vale per tutti i progetti e i subagent),
# piu' una regola scritta in ~/.claude/CLAUDE.md, cosi' gli agent non ci provano nemmeno.
#
# SCAVALCARE (solo tu, all'avvio della sessione: l'agent non puo' cambiarlo):
#   CLAUDE_ALLOW_PRIVATE=1 claude                 (anche: CLAUDE_ALLOW_PRIVATE=1 claude --resume)
# Per una sessione aperta dentro una cartella privata serve sempre.
#
# LIMITI: e' un filtro sul testo dei comandi, non una gabbia. Un comando costruito apposta (variabili,
# script, un programma che legge le cartelle da solo) puo' passare. Non vale per Codex, agy e Copilot,
# ne' per gli strumenti che leggono tutte le chat (ricerca nelle chat, bridge).
#
# USO:  ./private-dirs.sh [cartella ...]   aggiunge le cartelle all'elenco e applica
#       ./private-dirs.sh --check          stato e prova dell'hook, non modifica niente
# ROLLBACK: togli l'hook private-dirs da ~/.claude/settings.json (o ripristina un settings.json.bak-*),
#           rm ~/.claude/hooks/private-dirs.py, togli il blocco <!-- private-dirs --> da ~/.claude/CLAUDE.md.

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail

SETTINGS="$HOME/.claude/settings.json"
HOOK="$HOME/.claude/hooks/private-dirs.py"
LIST="$HOME/.claude/private-dirs.txt"
CLAUDE_MD="$HOME/.claude/CLAUDE.md"
MATCHER="Bash|Monitor|Read|Edit|Write|MultiEdit|NotebookEdit|Glob|Grep"
HOOK_CMD="python3 -I $HOOK"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && { CHECK_ONLY=1; shift; }
command -v jq >/dev/null 2>&1 || { echo "❌ $(t "jq is needed" "Serve jq"): sudo apt install -y jq"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "❌ $(t "python3 is needed" "Serve python3"): sudo apt install -y python3"; exit 1; }

registered() { [ -f "$SETTINGS" ] && jq -e --arg c "$HOOK_CMD" '[.hooks.PreToolUse[]?.hooks[]? | select(.command == $c)] | length > 0' "$SETTINGS" >/dev/null 2>&1; }

# $1 = JSON in ingresso; stampa "nega" o "ok"
probe() { printf '%s' "$1" | CLAUDE_ALLOW_PRIVATE='' python3 -I "$HOOK" | grep '"deny"' >/dev/null && echo nega || echo ok; }

selftest() {
    local d first fail=0 c
    first="$(sed 's/#.*//; s/[[:space:]]*$//; /^[[:space:]]*$/d' "$LIST" | sed -n 1p)"
    [ -n "$first" ] || { echo "ℹ️ $(t "Empty list: nothing to test." "Elenco vuoto: niente da provare.")"; return 0; }
    d="${first/#\~/$HOME}"
    while IFS='|' read -r want json; do
        c="$(probe "$json")"
        [ "$c" = "$want" ] || { echo "❌ $(t "test failed (expected $want)" "prova fallita (atteso $want)"): $json"; fail=1; }
    done <<EOF
nega|{"tool_name":"Read","cwd":"$HOME","tool_input":{"file_path":"$d/README.md"}}
nega|{"tool_name":"Bash","cwd":"$HOME","tool_input":{"command":"cd $(dirname "$d") && ls $(basename "$d")/"}}
nega|{"tool_name":"Bash","cwd":"$HOME","tool_input":{"command":"du -sh $(dirname "$d")"}}
nega|{"tool_name":"Grep","cwd":"$(dirname "$d")","tool_input":{"pattern":"x"}}
nega|{"tool_name":"Bash","cwd":"$d","tool_input":{"command":"git status"}}
ok|{"tool_name":"Bash","cwd":"$HOME","tool_input":{"command":"ls $(dirname "$d") && git clone https://example.org/x/$(basename "$d") $(dirname "$d")/sandbox-$(basename "$d")"}}
ok|{"tool_name":"Read","cwd":"$HOME","tool_input":{"file_path":"$HOME/.bashrc"}}
ok|{"tool_name":"Bash","cwd":"$HOME","tool_input":{"command":"du -sh $HOME/.cache"}}
EOF
    [ "$fail" -eq 0 ] && echo "✅ $(t "Hook tests passed (on $d)" "Prove dell'hook superate (su $d)")"
    return "$fail"
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    echo "$(t List Elenco) ($LIST):"; sed 's/^/  /' "$LIST" 2>/dev/null || echo "  ($(t missing assente))"
    [ -f "$HOOK" ] && echo "✅ Hook: $HOOK" || echo "❌ $(t "Hook missing" "Hook assente")"
    registered && echo "✅ $(t "Hook registered in settings.json" "Hook registrato in settings.json") (matcher $MATCHER)" || echo "❌ $(t "Hook not registered" "Hook non registrato")"
    grep -q '<!-- private-dirs:start -->' "$CLAUDE_MD" 2>/dev/null && echo "✅ $(t "Rule in" "Regola in") $CLAUDE_MD" || echo "❌ $(t "Rule missing from" "Regola assente da") $CLAUDE_MD"
    [ -f "$HOOK" ] && [ -f "$LIST" ] && selftest
    exit 0
fi

mkdir -p "$(dirname "$HOOK")"
touch "$LIST"
for d in "$@"; do
    d="${d%/}"
    case "$d" in "$HOME"/*) d="~${d#"$HOME"}" ;; esac
    grep -qxF "$d" "$LIST" || { echo "$d" >> "$LIST"; echo "➕ $d"; }
done

cat > "$HOOK" <<'PY'
#!/usr/bin/env python3
# private-dirs.py — hook PreToolUse di Claude Code, scritto da agents-pc-setup/tools/private-dirs.sh
# (rilancialo per aggiornarlo). Nega l'accesso alle cartelle di ~/.claude/private-dirs.txt: vedi l'intestazione
# di quello script. Scavalcare: CLAUDE_ALLOW_PRIVATE=1 claude ...
# Qualunque errore interno = via libera: un hook rotto non deve bloccare il lavoro.
import json, os, re, shlex, subprocess, sys

HOME = os.path.expanduser("~")
RECURSIVE = re.compile(r"(^|[;&|(`\s])(find|du|ncdu|tree|rg|ag|fd|fdfind|rsync|tar|zip|7z|locate|"
                       r"grep\s+(-\w*[rR]\w*|--recursive)|egrep\s+-\w*[rR]|ls\s+-\w*R|cp\s+-\w*[rRa]|"
                       r"chmod\s+-R|chown\s+-R|rm\s+-\w*[rR])\b")
TMUX_READ = re.compile(r"\b(capture-pane|capturep|send-keys|send|pipe-pane|pipep|respawn-pane|respawnp|"
                       r"save-buffer|show-buffer|copy-mode|attach|attach-session|switch-client|switchc|"
                       r"join-pane|joinp|move-pane|movep|swap-pane|swapp)\b")


def deny(why):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse", "permissionDecision": "deny",
        "permissionDecisionReason": why + " Private folder by the user's choice (~/.claude/private-dirs.txt): "
        "do not try other ways to reach it; if you really need it, ask the user."}}))
    sys.exit(0)


def norm(p, cwd):
    p = os.path.expandvars(os.path.expanduser(p))
    if not os.path.isabs(p):
        p = os.path.join(cwd, p)
    return os.path.realpath(p)


def inside(p, d):
    return p == d or p.startswith(d + "/")


def ancestor(p, d):
    p = p.rstrip("/") or "/"
    return d.startswith(p if p == "/" else p + "/")


def main():
    if os.environ.get("CLAUDE_ALLOW_PRIVATE"):
        return
    try:
        lines = open(os.path.join(HOME, ".claude", "private-dirs.txt")).read().splitlines()
    except OSError:
        return
    dirs = [os.path.realpath(os.path.expanduser(l.split("#", 1)[0].strip())) for l in lines]
    dirs = [d for d in dirs if d and d != "/" and d != HOME]
    if not dirs:
        return
    data = json.load(sys.stdin)
    tool = data.get("tool_name") or ""
    inp = data.get("tool_input") or {}
    cwd = os.path.realpath(data.get("cwd") or os.getcwd())
    keys = [re.sub(r"[^A-Za-z0-9]", "-", d) for d in dirs]          # cartelle delle chat di Claude
    resurrect = os.path.join(HOME, ".tmux", "resurrect")

    def blocked(p):
        if any(inside(p, d) for d in dirs) or inside(p, resurrect):
            return True
        b = os.path.basename(p) if p.startswith(os.path.join(HOME, ".claude", "projects") + "/") else ""
        rel = p[len(os.path.join(HOME, ".claude", "projects")) + 1:] if b else ""
        top = rel.split("/", 1)[0] if rel else ""
        return any(top == k or top.startswith(k + "-") for k in keys)

    for d in dirs:
        if inside(cwd, d):
            deny(f"This session is open inside {d}.")

    if tool in ("Read", "Edit", "Write", "MultiEdit", "NotebookEdit", "Glob", "Grep"):
        roots = [inp.get(k) for k in ("file_path", "path", "notebook_path") if inp.get(k)]
        pat = inp.get("pattern") or ""
        if tool == "Glob" and (pat.startswith("/") or pat.startswith("~")):
            roots.append(re.split(r"[*?\[{]", pat, 1)[0] or "/")
        for r in roots:
            if blocked(norm(r, cwd)):
                deny(f"{tool} on {r}: it is a private folder.")
        if tool == "Grep" or (tool == "Glob" and "**" in pat):
            for r in (roots or [cwd]):
                rp = norm(r, cwd)
                for d in dirs:
                    if ancestor(rp, d):
                        deny(f"The search in {rp} would go through {d}: search in a specific subfolder.")
        return

    if tool not in ("Bash", "Monitor"):
        return
    cmd = inp.get("command") or ""
    text = re.sub(r"(?:https?|ssh|git)://\S+|git@\S+", " ", cmd)   # gli URL non sono cartelle di qui
    for d, k in zip(dirs, keys):
        name = os.path.basename(d)
        if re.search(r"(?<![\w.-])" + re.escape(name) + r"(?![\w.-])", text) or k in text:
            deny(f"The command names {d}.")
    if ".tmux/resurrect" in text:
        deny("The command reads the tmux-resurrect pane archive (it also holds the private panes).")

    # comandi ricorsivi: pezzo per pezzo della riga (; && || | a capo), con la cartella in cui si trova
    # dopo i "cd" precedenti; contano i percorsi di quel pezzo, o la cartella stessa se non ne ha
    here = cwd
    for seg in re.split(r"&&|\|\||[;|\n]", text):
        try:
            tokens = shlex.split(seg, comments=False)
        except ValueError:
            tokens = seg.split()
        tokens = [t.replace("${HOME}", HOME).replace("$HOME", HOME) for t in tokens]
        if tokens[:1] == ["cd"]:
            here = norm(tokens[1] if len(tokens) > 1 else HOME, here)
            continue
        if not RECURSIVE.search(" " + seg):
            continue
        paths = [t for t in tokens[1:] if t.startswith(("/", "~", ".")) and not t.startswith("-")]
        for t in paths:
            p = norm(t, here)
            for d in dirs:
                if ancestor(p, d):
                    deny(f"{t} contains {d}: a recursive command would go through it. Run it on the "
                         f"subfolders you need.")
        if not paths and any(ancestor(here, d) for d in dirs):
            deny(f"A recursive command from {here} would go through a private folder: name the subfolders.")

    if re.search(r"\btmux\b", text) and TMUX_READ.search(text):
        for t in re.findall(r"-[st]\s*['\"]?([^\s'\";|&)]+)", text):
            try:
                out = subprocess.run(["tmux", "display-message", "-p", "-t", t,
                                      "#{session_name}\t#{pane_current_path}\t#{pane_start_path}"],
                                     capture_output=True, text=True, timeout=2).stdout.strip()
            except Exception:
                continue
            if not out:
                continue
            session, *paths = out.split("\t")
            for d in dirs:
                if os.path.basename(d) in session or any(p and inside(os.path.realpath(p), d) for p in paths):
                    deny(f"The tmux pane {t} is open in {d} (or the session carries its name).")


try:
    main()
except SystemExit:
    raise
except Exception:
    pass
PY
chmod 755 "$HOOK"
python3 -I -m py_compile "$HOOK" 2>/dev/null || { echo "❌ $(t "Invalid hook: not registering it" "Hook non valido: non lo registro")"; exit 1; }
rm -rf "$(dirname "$HOOK")/__pycache__"
selftest || { echo "❌ $(t "The hook tests do not pass: not registering it" "Le prove dell'hook non passano: non lo registro")"; exit 1; }

if ! registered; then
    [ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
    jq -e . "$SETTINGS" >/dev/null 2>&1 || { echo "❌ $SETTINGS $(t "is not valid JSON: leaving it alone." "non e' JSON valido: non lo tocco.")"; exit 1; }
    cp "$SETTINGS" "$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
    tmp="$(mktemp)"
    jq --arg c "$HOOK_CMD" --arg m "$MATCHER" \
        '.hooks.PreToolUse = ([{matcher: $m, hooks: [{type: "command", command: $c, timeout: 5}]}] + (.hooks.PreToolUse // []))' \
        "$SETTINGS" > "$tmp" && jq -e . "$tmp" >/dev/null && mv "$tmp" "$SETTINGS"
    echo "✅ $(t "Hook registered in $SETTINGS (backup next to it)" "Hook registrato in $SETTINGS (backup accanto)")"
else
    echo "✅ $(t "Hook already registered" "Hook gia' registrato")"
fi

# regola scritta per tutte le sessioni di Claude Code (fra marcatori: rilanciando si aggiorna), nella
# lingua scelta: il CLAUDE.md lo legge anche la persona
if [ "$LINGUA" = it ]; then
    regola="## Cartelle private
Queste cartelle sono PRIVATE: non leggerle, non elencarle, non cercarci dentro, non misurarle, non
modificarle, non guardare ne' pilotare i pannelli tmux aperti li' e non leggere le chat di Claude nate li'.
Se un compito sembra richiederlo, fermati e chiedi all'utente. Un hook lo impone (scritto da
agents-pc-setup/tools/private-dirs.sh); l'utente puo' scavalcarlo avviando Claude con
CLAUDE_ALLOW_PRIVATE=1, e solo lui."
else
    regola="## Private folders
These folders are PRIVATE: do not read them, list them, search inside them, measure them or
change them, do not look at or drive the tmux panes open there and do not read the Claude chats started there.
If a task seems to need it, stop and ask the user. A hook enforces this (written by
agents-pc-setup/tools/private-dirs.sh); the user can override it by starting Claude with
CLAUDE_ALLOW_PRIVATE=1, and only the user."
fi
block="<!-- private-dirs:start -->
$regola
$(sed 's/#.*//; s/[[:space:]]*$//; /^[[:space:]]*$/d; s/^/- /' "$LIST")
<!-- private-dirs:end -->"
touch "$CLAUDE_MD"
BLOCK="$block" python3 - "$CLAUDE_MD" <<'PY'
import os, re, sys
p = sys.argv[1]
s = open(p).read()
b = os.environ["BLOCK"]
s2 = re.sub(r"<!-- private-dirs:start -->.*?<!-- private-dirs:end -->", lambda m: b, s, flags=re.S)
if s2 == s and b not in s:
    s2 = (s.rstrip("\n") + "\n\n" if s.strip() else "") + b + "\n"
open(p, "w").write(s2)
PY
echo "✅ $(t "Rule in" "Regola in") $CLAUDE_MD"
echo "ℹ️ $(t "It applies to the Claude Code sessions opened from now on; the ones already open get it when restarted." "Vale per le sessioni di Claude Code aperte da ora; quelle gia' aperte la prendono al riavvio.")"
echo "   $(t Override Scavalcare): CLAUDE_ALLOW_PRIVATE=1 claude"
