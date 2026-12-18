#!/bin/bash
# mac/setup.sh — agents-pc-setup on macOS. One question picks the profile:
#   remoto      this Mac works for you and is reached from the other PCs: tmux session at login, the
#               agents (Claude Code, Codex, agy) with the global rules, ssh with keys only (Remote Login),
#               no sleep on the charger, a way in (the VPN of the home router, such as WireGuard on a
#               FRITZ!Box: nothing to install here; or Tailscale) and the personal tools (claude-account,
#               chat search, Telegram/Discord bridge, codex-autoresume)
#   postazione  from this Mac you open the other PCs: ssh key, the client of their network (WireGuard,
#               Tailscale, Twingate), kitty, remote-pcs (one app icon per PC: a kitty window already in
#               the PC's tmux over ssh, with the forwarded ports)
#   entrambi    both
# Every answer is saved in ~/.config/agents-pc-setup/scelte and not asked again (--ask asks again).
# Written for the bash 3.2 of macOS: lib/common.sh (apt, systemd, bash 4) is for Ubuntu.
#
# Usage:  mac/setup.sh [--profile remoto|postazione|entrambi] [--ask] [--lang en|it]

set -o pipefail

QUI="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup"
SCELTE="$CONFIG_DIR/scelte"
GITHUB_OWNER="${GITHUB_OWNER:-andrea-barbato}"
# the personal tools go next to agents-pc-setup, wherever it was cloned
CODE_DIR="${CODE_DIR:-$(dirname "$QUI")}"
ASK_AGAIN=0
PROFILE=""
LINGUA=""
SUMMARY=""

# ---------- messages and saved choices ----------
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
title() { printf '\n━━━ %s ━━━\n' "$(t "$@")"; }
ok()    { echo "✅ $(t "$@")"; }
info()  { echo "ℹ️  $(t "$@")"; }
warn()  { echo "⚠️ $(t "$@")"; }
step()  { echo "▶ $(t "$@")"; }
die()   { echo "❌ $(t "$@")" >&2; exit 1; }
note()  { SUMMARY="$SUMMARY
$(t "$@")"; }
interactive() { [ -t 0 ]; }

scelta() { [ -f "$SCELTE" ] && grep -m1 "^$1=" "$SCELTE" | cut -d= -f2-; }
salva() {
    mkdir -p "$CONFIG_DIR"
    local tmp
    tmp="$(mktemp "$CONFIG_DIR/.scelte.XXXXXX")"
    { grep -v "^$1=" "$SCELTE" 2>/dev/null; echo "$1=$2"; } > "$tmp"
    mv "$tmp" "$SCELTE"
}

# ask_yn KEY "question" "domanda" S|N — 0 for yes; the answer is saved
ask_yn() {
    local key="$1" q def="${4:-S}" saved r
    q="$(t "$2" "$3")"
    saved="$(scelta "$key")"
    if [ -n "$saved" ] && [ "$ASK_AGAIN" != 1 ]; then
        echo "   $q → $saved ($(t "saved choice" "scelta salvata"))"
        [ "$saved" = si ]
        return
    fi
    case "$saved" in si) def=S ;; no) def=N ;; esac
    if ! interactive; then
        [ "$def" = S ]
        return
    fi
    if [ "$def" = S ]; then read -r -p "❓ $q $(t "[Y/n]" "[S/n]") " r || r=""; else read -r -p "❓ $q $(t "[y/N]" "[s/N]") " r || r=""; fi
    case "$r" in
        "") [ "$def" = S ] && r=si || r=no ;;
        [sSyY]*) r=si ;;
        *) r=no ;;
    esac
    salva "$key" "$r"
    [ "$r" = si ]
}

# ask_choice KEY "question" "domanda" DEFAULT option... — the answer goes in REPLY_CHOICE
ask_choice() {
    local key="$1" q def="$4" saved r i o
    q="$(t "$2" "$3")"
    shift 4
    saved="$(scelta "$key")"
    if [ -n "$saved" ] && [ "$ASK_AGAIN" != 1 ]; then
        echo "   $q → $saved ($(t "saved choice" "scelta salvata"))"
        REPLY_CHOICE="$saved"
        return
    fi
    [ -n "$saved" ] && def="$saved"
    if ! interactive; then REPLY_CHOICE="$def"; return; fi
    while true; do
        echo "❓ $q"
        i=1
        for o in "$@"; do
            if [ "$o" = "$def" ]; then echo "   $i) $o  ($(t default predefinita))"; else echo "   $i) $o"; fi
            i=$((i + 1))
        done
        read -r -p "   $(t "Number or name [Enter = $def]: " "Numero o nome [Invio = $def]: ")" r || r=""
        [ -z "$r" ] && r="$def"
        i=1
        for o in "$@"; do
            if [ "$r" = "$o" ] || [ "$r" = "$i" ]; then REPLY_CHOICE="$o"; salva "$key" "$o"; return; fi
            i=$((i + 1))
        done
        warn "Not a valid answer: $r" "Risposta non valida: $r"
    done
}

has() { command -v "$1" >/dev/null 2>&1; }
cask() {  # $1 Homebrew cask, $2 name to show
    if brew install --cask "$1"; then ok "$2"; else warn "$2 not installed" "$2 non installato"; fi
}
remote_profile()  { [ "$PROFILE" = remoto ] || [ "$PROFILE" = entrambi ]; }
station_profile() { [ "$PROFILE" = postazione ] || [ "$PROFILE" = entrambi ]; }

# block_in FILE NAME CONTENT — the lines between "# >>> NAME >>>" and "# <<< NAME <<<", written or updated
block_in() {
    local file="$1" name="$2" content="$3"
    touch "$file"
    BLOCK="# >>> $name >>>
$content
# <<< $name <<<" python3 - "$file" "$name" <<'PY'
import os, re, sys
path, name = sys.argv[1], sys.argv[2]
block = os.environ["BLOCK"]
s = open(path).read()
pattern = re.compile(r"# >>> " + re.escape(name) + r" >>>\n.*?# <<< " + re.escape(name) + r" <<<\n?", re.S)
if pattern.search(s):
    new = pattern.sub(lambda _: block + "\n", s, count=1)
else:
    new = (s.rstrip("\n") + "\n\n" if s.strip() else "") + block + "\n"
if new != s:
    open(path, "w").write(new)
PY
}

# ---------- options ----------
while [ $# -gt 0 ]; do
    case "$1" in
        --profile) PROFILE="${2:-}"; shift ;;
        --ask) ASK_AGAIN=1 ;;
        --lang) LINGUA="${2:-}"; shift ;;
        -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $1 (--help)" >&2; exit 2 ;;
    esac
    shift
done
[ "$(uname -s)" = Darwin ] || { echo "This is the setup for macOS: on Ubuntu use ./setup.sh" >&2; exit 1; }

# language: --lang, then the saved one, then asked (default from the system)
[ -n "$LINGUA" ] || LINGUA="$(scelta lingua)"
if [ -z "$LINGUA" ] || [ "$ASK_AGAIN" = 1 ]; then
    case "${LANG:-}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac
    if interactive; then
        read -r -p "❓ Language / Lingua: 1) English  2) Italiano [Enter = $LINGUA]: " r || r=""
        case "$r" in 1|en*|En*) LINGUA=en ;; 2|it*|It*) LINGUA=it ;; esac
    fi
fi
case "$LINGUA" in en|it) ;; *) LINGUA=en ;; esac
salva lingua "$LINGUA"
export LINUX_SETUP_LANG="$LINGUA"

# profile: --profile, then the saved one, then asked
case "$PROFILE" in ""|remoto|postazione|entrambi) ;; *) die "--profile: remoto | postazione | entrambi" ;; esac
if [ -n "$PROFILE" ]; then
    salva profilo "$PROFILE"
else
    echo
    info "Profiles: remoto = this Mac works and is reached from the other PCs (agents, tmux, ssh, bridge);" \
         "Profili: remoto = questo Mac lavora e lo raggiungi dagli altri PC (agent, tmux, ssh, bridge);"
    info "postazione = from this Mac you open the other PCs; entrambi = both." \
         "postazione = da questo Mac apri gli altri PC; entrambi = tutte e due."
    ask_choice profilo "Profile of this Mac?" "Profilo di questo Mac?" entrambi remoto postazione entrambi
    PROFILE="$REPLY_CHOICE"
fi

echo
echo "🍎 agents-pc-setup — macOS $(sw_vers -productVersion 2>/dev/null), $(uname -m), $(t profile profilo): $PROFILE"

# ---------- 0. Command Line Tools and Homebrew ----------
title "Command Line Tools and Homebrew" "Command Line Tools e Homebrew"
if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install 2>/dev/null
    die "Install the Command Line Tools in the window that just opened, then run this script again." \
        "Installa i Command Line Tools dalla finestra che si e' appena aperta, poi rilancia questo script."
fi
ok "Command Line Tools"
BREW=""
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && BREW="$b" && break; done
if [ -z "$BREW" ]; then
    interactive || die "Homebrew is missing: run this script in a terminal (it installs it) or see https://brew.sh" \
                       "Manca Homebrew: lancia questo script in un terminale (lo installa) o vedi https://brew.sh"
    info "Homebrew installs the programs (official installer from brew.sh; it asks for your password)." \
         "Homebrew installa i programmi (installer ufficiale da brew.sh; chiede la tua password)."
    f="$(mktemp)"
    curl -fsSL --proto '=https' -o "$f" https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
        || die "Homebrew installer download failed" "Download dell'installer di Homebrew non riuscito"
    /bin/bash "$f" || die "Homebrew was not installed" "Homebrew non e' stato installato"
    rm -f "$f"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && BREW="$b" && break; done
    [ -n "$BREW" ] || die "Homebrew not found after the installation" "Homebrew non trovato dopo l'installazione"
fi
eval "$("$BREW" shellenv)"
# login shells (Terminal, ssh, the panes of tmux) find Homebrew and ~/.local/bin
block_in "$HOME/.zprofile" "agents-pc-setup path" "eval \"\$($BREW shellenv)\"
case \":\$PATH:\" in *\":\$HOME/.local/bin:\"*) ;; *) export PATH=\"\$HOME/.local/bin:\$PATH\" ;; esac"
mkdir -p "$HOME/.local/bin"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
ok "Homebrew: $("$BREW" --version | head -n 1)"

# ---------- 1. base ----------
title "Base tools" "Strumenti di base"
# git comes with the Command Line Tools (/usr/bin/git): Homebrew's git can need a build from source,
# slow and failing on some Macs, for nothing. Homebrew's output stays visible: a long build looks stuck.
step "brew install bash gh jq tmux node"
brew install bash gh jq tmux node || warn "brew install did not finish: see above" "brew install non e' finito: vedi sopra"
# from here "bash" is the one of Homebrew (the tools of this repository and of the personal tools need bash 4+)
hash -r
for c in git gh jq tmux node; do has "$c" && ok "$c: $("$c" --version 2>/dev/null | head -n 1)"; done
note "✅ base: bash, gh, jq, tmux, node (git: Command Line Tools)"

# ---------- 2. tmux ----------
title "tmux" "tmux"
if remote_profile; then
    # the session at login, and every ssh login lands in it
    bash "$QUI/tools/tmux.sh" --autostart
else
    bash "$QUI/tools/tmux.sh" --no-autostart
fi
note "✅ tmux"

# ---------- 3. this Mac reachable (remoto) ----------
if remote_profile; then
    title "Reaching this Mac (ssh)" "Raggiungere questo Mac (ssh)"
    if sudo -n true 2>/dev/null || interactive; then
        info "sudo: your Mac password, for Remote Login, ssh and sleep." "sudo: la password del Mac, per Accesso remoto, ssh e sospensione."
        sudo -v || warn "No sudo: Remote Login, ssh and sleep are left as they are." "Niente sudo: Accesso remoto, ssh e sospensione restano come sono."
    fi
    # Remote Login = the ssh server of macOS. From the command line it needs Full Disk Access for the
    # terminal: if refused, the Sharing settings open and you turn it on there.
    remote_login_on() { case "$(sudo -n systemsetup -getremotelogin 2>/dev/null)" in *": On"*|*": on"*) return 0 ;; esac; return 1; }
    if remote_login_on; then
        ok "Remote Login (ssh) on" "Accesso remoto (ssh) attivo"
    elif sudo -n systemsetup -setremotelogin on >/dev/null 2>&1 && remote_login_on; then
        ok "Remote Login (ssh) turned on" "Accesso remoto (ssh) attivato"
    else
        warn "Turn on Remote Login yourself: System Settings > General > Sharing > Remote Login (opening it now)." \
             "Attiva tu l'Accesso remoto: Impostazioni di Sistema > Generali > Condivisione > Accesso remoto (lo apro adesso)."
        open "x-apple.systempreferences:com.apple.Sharing-Settings.extension" 2>/dev/null || true
        note "⚠️ $(t "Remote Login: turn it on in System Settings > General > Sharing" "Accesso remoto: attivalo in Impostazioni di Sistema > Generali > Condivisione")"
    fi
    # keys only, once there is a key to get in with (otherwise you would lock yourself out)
    if [ -s "$HOME/.ssh/authorized_keys" ] && grep -qE '^(ssh-|ecdsa-|sk-)' "$HOME/.ssh/authorized_keys"; then
        if ask_yn accesso.solo-chiavi "ssh: turn off the password login (only the keys stay)?" \
                  "ssh: togliere l'accesso con la password (restano solo le chiavi)?" S; then
            if grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/\*' /etc/ssh/sshd_config 2>/dev/null; then
                if printf '%s\n' "# agents-pc-setup: keys only" "PasswordAuthentication no" "KbdInteractiveAuthentication no" \
                        | sudo tee /etc/ssh/sshd_config.d/100-agents-pc-setup.conf >/dev/null && sudo /usr/sbin/sshd -t; then
                    ok "ssh: keys only" "ssh: solo chiavi"
                else
                    sudo rm -f /etc/ssh/sshd_config.d/100-agents-pc-setup.conf
                    warn "ssh configuration not valid: left as it was" "configurazione di ssh non valida: lasciata com'era"
                fi
            else
                warn "/etc/ssh/sshd_config does not read sshd_config.d: add PasswordAuthentication no by hand" \
                     "/etc/ssh/sshd_config non legge sshd_config.d: aggiungi a mano PasswordAuthentication no"
            fi
        fi
    else
        info "No key in ~/.ssh/authorized_keys yet: password login stays. Add the key of the PC you come from (ssh-copy-id), then run this again." \
             "Nessuna chiave in ~/.ssh/authorized_keys: resta l'accesso con la password. Aggiungi la chiave del PC da cui arrivi (ssh-copy-id), poi rilancia."
        note "ℹ️ $(t "ssh: add the key of your other PCs to ~/.ssh/authorized_keys, then run mac/setup.sh again (keys only)" "ssh: aggiungi la chiave degli altri PC in ~/.ssh/authorized_keys, poi rilancia mac/setup.sh (solo chiavi)")"
    fi
    if ask_yn accesso.niente-sospensione "Never sleep on the charger (the screen still turns off)?" \
              "Mai in stop con il caricatore (lo schermo si spegne lo stesso)?" S; then
        if sudo -n pmset -c sleep 0 disksleep 0 2>/dev/null; then
            ok "No sleep on the charger" "Niente stop con il caricatore"
        else
            warn "pmset failed: sudo pmset -c sleep 0" "pmset non riuscito: sudo pmset -c sleep 0"
        fi
        info "A MacBook with the lid closed still sleeps, unless it has an external screen." \
             "Un MacBook con il coperchio chiuso va comunque in stop, a meno che non abbia uno schermo esterno."
    fi
    info "Way in from outside: the VPN of the home router (e.g. WireGuard on a FRITZ!Box) needs nothing here;" \
         "Strada da fuori: la VPN del router di casa (per esempio WireGuard sul FRITZ!Box) qui non vuole niente;"
    info "Tailscale is an app on both sides." "Tailscale e' un'app da tutte e due le parti."
    ask_choice accesso.via "How do the other PCs reach this Mac?" "Come arrivano a questo Mac gli altri PC?" router router tailscale nessuna
    case "$REPLY_CHOICE" in
        router)
            ip="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)"
            ok "Router VPN: in the router reserve the address ${ip:-?} for this Mac (name: $(scutil --get LocalHostName 2>/dev/null).local)" \
               "VPN del router: nel router prenota l'indirizzo ${ip:-?} per questo Mac (nome: $(scutil --get LocalHostName 2>/dev/null).local)"
            note "ℹ️ $(t "Router: reserve the address ${ip:-?} for this Mac (FRITZ!Box: Home Network > Network > edit > always the same IPv4 address)" "Router: prenota l'indirizzo ${ip:-?} per questo Mac (FRITZ!Box: Rete domestica > Rete > modifica > assegna sempre lo stesso indirizzo IPv4)")" ;;
        tailscale)
            step "brew install --cask tailscale-app"
            if brew install --cask tailscale-app; then
                ok "Tailscale: open the app, log in and keep it on at login" "Tailscale: apri l'app, fai l'accesso e lasciala accesa all'avvio"
            else
                warn "Tailscale not installed" "Tailscale non installato"
            fi
            note "ℹ️ $(t "Tailscale: open the app and log in" "Tailscale: apri l'app e fai l'accesso")" ;;
    esac
    note "✅ $(t "reachable: ssh" "raggiungibile: ssh") ($REPLY_CHOICE)"
fi

# ---------- 4. agents (every profile: zero, one or more) ----------
# Claude Code is proposed everywhere (on a postazione too, to ask it for help: it reads AGENTS.md);
# Codex and agy on the Mac that works (remoto).
AGENTS_DONE=""
def_others=N; remote_profile && def_others=S
{
    title "Agents" "Agent"
    info "Which agents: none, one or more of Claude Code, Codex, agy." "Quali agent: nessuno, uno o piu' tra Claude Code, Codex, agy."
    run_installer() {  # $1 name, $2 https URL: download to a file, then run it (never half a script)
        local f rc
        f="$(mktemp)"
        curl -fsSL --proto '=https' -o "$f" "$2" || { rm -f "$f"; warn "$1: installer download failed ($2)" "$1: download dell'installer non riuscito ($2)"; return 1; }
        step "Official installer of $1 ($2)" "Installer ufficiale di $1 ($2)"
        bash "$f"; rc=$?
        rm -f "$f"
        return $rc
    }
    if ask_yn agenti.claude "Install Claude Code?" "Installare Claude Code?" S; then
        has claude || run_installer "Claude Code" https://claude.ai/install.sh || warn "Claude Code not installed" "Claude Code non installato"
        has claude && ok "Claude Code: $(claude --version 2>/dev/null)" && AGENTS_DONE="$AGENTS_DONE claude"
        # the chats are never deleted (the default is 30 days)
        s="$HOME/.claude/settings.json"
        mkdir -p "$HOME/.claude"
        [ -f "$s" ] || echo '{}' > "$s"
        if [ "$(jq -r '.cleanupPeriodDays // empty' "$s" 2>/dev/null)" != 73000 ]; then
            tmp="$(mktemp)" && jq '.cleanupPeriodDays = 73000' "$s" > "$tmp" && mv "$tmp" "$s" && ok "Claude Code: chats never deleted" "Claude Code: chat mai cancellate"
        fi
    fi
    if ask_yn agenti.codex "Install Codex CLI?" "Installare Codex CLI?" "$def_others"; then
        if ! has codex; then step "npm install -g @openai/codex"; npm install -g --silent @openai/codex >/dev/null || warn "Codex not installed" "Codex non installato"; fi
        has codex && ok "Codex: $(codex --version 2>/dev/null)" && AGENTS_DONE="$AGENTS_DONE codex"
    fi
    if ask_yn agenti.agy "Install agy (Antigravity CLI)?" "Installare agy (Antigravity CLI)?" "$def_others"; then
        has agy || run_installer "agy (Antigravity)" https://antigravity.google/cli/install.sh || warn "agy not installed" "agy non installato"
        hash -r
        has agy && ok "agy: $(agy --version 2>/dev/null | head -n 1)" && AGENTS_DONE="$AGENTS_DONE agy"
    fi
    # the global rules of every agent (English, sudo through tmux, provenance in pull requests)
    [ -z "$AGENTS_DONE" ] || bash "$QUI/tools/agent-rules.sh" | sed 's/^/   /'
    note "✅ $(t agents agent):${AGENTS_DONE:- $(t none nessuno)}"
    [ -n "$AGENTS_DONE" ] && info "Log in to each agent:$AGENTS_DONE (each asks the first time)." \
                                  "Fai l'accesso a ogni agent:$AGENTS_DONE (ognuno lo chiede la prima volta)."
    true
}

if remote_profile; then
    # ---------- 5. personal tools (remoto) ----------
    title "Personal tools of $GITHUB_OWNER" "Strumenti personali di $GITHUB_OWNER"
    def_claude=N; case " $AGENTS_DONE " in *" claude "*) def_claude=S ;; esac
    def_codex=N;  case " $AGENTS_DONE " in *" codex "*) def_codex=S ;; esac
    TOOLS=""
    ask_yn agenti.personali.claude-account "claude-account (several Claude accounts)?" "claude-account (piu' account Claude)?" "$def_claude" && TOOLS="$TOOLS agents-account-switcher"
    ask_yn agenti.personali.chat-search "chat search (agent-chat-search; the PR provenance rule uses it)?" "ricerca nelle chat (agent-chat-search; la usa la regola della provenienza nelle PR)?" S && TOOLS="$TOOLS agents-chat-search"
    ask_yn agenti.personali.bridge "Telegram/Discord bridge (talk to the agents from the phone)?" "bridge Telegram/Discord (parlare con gli agent dal telefono)?" S && TOOLS="$TOOLS agents-telegram-discord-bridge"
    if [ "$def_codex" = S ]; then
        ask_yn agenti.personali.codex-autoresume "codex-autoresume (Codex resumes by itself after a limit)?" "codex-autoresume (Codex riparte da solo dopo un limite)?" S && TOOLS="$TOOLS agents-codex-autoresume"
    fi
    if [ -n "$TOOLS" ]; then
        if ! gh auth status >/dev/null 2>&1; then
            info "GitHub login (some of the tools are private): a code appears, open the link on any device." \
                 "Accesso a GitHub (alcuni strumenti sono privati): compare un codice, apri il link da qualsiasi dispositivo."
            interactive && gh auth login --web --hostname github.com --git-protocol https && gh auth setup-git
        fi
        for r in $TOOLS; do
            dir="$CODE_DIR/$r"
            if [ -d "$dir/.git" ]; then
                git -C "$dir" pull --ff-only -q 2>/dev/null || info "$r: not updated (local changes?)" "$r: non aggiornato (modifiche locali?)"
            else
                step "gh repo clone $GITHUB_OWNER/$r"
                gh repo clone "$GITHUB_OWNER/$r" "$dir" -- -q || { warn "$r: clone failed (gh auth login?)" "$r: clone non riuscito (gh auth login?)"; continue; }
            fi
            if [ -f "$dir/install.sh" ]; then
                step "$r: install.sh"
                (cd "$dir" && bash ./install.sh) || warn "$r: install.sh failed" "$r: install.sh non riuscito"
            fi
        done
        note "✅ $(t "personal tools in" "strumenti personali in") $CODE_DIR:$TOOLS"
        case "$TOOLS" in *bridge*) note "ℹ️ $(t "bridge: create the bot and start it with $CODE_DIR/agents-telegram-discord-bridge/setup.sh" "bridge: crea il bot e avvialo con $CODE_DIR/agents-telegram-discord-bridge/setup.sh")" ;; esac
    fi
fi

# ---------- 6. this Mac opens the other PCs (postazione) ----------
if station_profile; then
    title "Opening the other PCs" "Aprire gli altri PC"
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
        step "ssh-keygen -t ed25519 ($(t "a passphrase is recommended: the keychain of the Mac remembers it" "consigliata una passphrase: la ricorda il portachiavi del Mac"))"
        ssh-keygen -t ed25519 -C "$(id -un)@$(scutil --get LocalHostName 2>/dev/null)" -f "$HOME/.ssh/id_ed25519" \
            || warn "ssh key not created" "chiave ssh non creata"
    fi
    # the passphrase stays in the keychain of the Mac
    block_in "$HOME/.ssh/config" "agents-pc-setup keychain" "Host *
    # UseKeychain exists only in the ssh of Apple: an OpenSSH from Homebrew would refuse the whole file
    IgnoreUnknown UseKeychain
    UseKeychain yes
    AddKeysToAgent yes"
    chmod 600 "$HOME/.ssh/config"
    [ -f "$HOME/.ssh/id_ed25519.pub" ] && ok "ssh key: $HOME/.ssh/id_ed25519.pub" "chiave ssh: $HOME/.ssh/id_ed25519.pub"
    note "ℹ️ $(t "ssh key of this Mac: put it on each remote PC with ssh-copy-id user@pc" "chiave ssh di questo Mac: mettila su ogni PC remoto con ssh-copy-id utente@pc")"
    if ask_yn postazione.kitty "Install kitty (terminal: copy and paste of images, works well with tmux)?" \
              "Installare kitty (terminale: copia e incolla delle immagini, va bene con tmux)?" S; then
        cask kitty kitty
    fi
    info "Client of the network of your PCs:" "Client della rete dei tuoi PC:"
    if ask_yn postazione.wireguard "WireGuard (e.g. the VPN of a FRITZ!Box; from the App Store)?" \
              "WireGuard (per esempio la VPN del FRITZ!Box; dall'App Store)?" S; then
        open "macappstore://apps.apple.com/app/id1451685025" 2>/dev/null || true
        note "ℹ️ $(t "WireGuard: install it from the App Store page just opened, then import the file the FRITZ!Box gives you (Internet > Permit Access > VPN (WireGuard))" "WireGuard: installalo dalla pagina dell'App Store appena aperta, poi importa il file che ti da' il FRITZ!Box (Internet > Abilitazioni > VPN (WireGuard))")"
    fi
    if ask_yn postazione.tailscale "Tailscale?" "Tailscale?" N; then
        cask tailscale-app Tailscale
    fi
    if ask_yn postazione.twingate "Twingate client?" "Client Twingate?" N; then
        cask twingate Twingate
    fi
    # remote-pcs: one app icon per PC, opens a kitty window already in the PC's tmux (ssh), with the
    # forwarded ports. In ~/.local/bin as "remote-pcs"; the icons go in ~/Applications.
    ln -sf "$QUI/tools/remote-pcs-mac" "$HOME/.local/bin/remote-pcs"
    bash "$QUI/tools/remote-pcs-mac" refresh >/dev/null 2>&1 || true
    ok "remote-pcs: $(t "the \"Remote PCs\" icon adds a PC; one icon per PC opens its terminal" "l'icona \"PC remoti\" aggiunge un PC; un'icona per PC ne apre il terminale")"
    note "ℹ️ $(t "Remote PCs: the \"Remote PCs\" app (or remote-pcs) adds a PC; each PC gets an icon in ~/Applications. ssh user@pc works too." "PC remoti: l'app \"PC remoti\" (o remote-pcs) aggiunge un PC; ogni PC ha un'icona in ~/Applications. Funziona anche ssh utente@pc.")"
fi

title "Summary" "Riepilogo"
printf '%s\n' "$SUMMARY" | sed '/^$/d'
echo
echo "🏁 $(t "Done. Open a new terminal (PATH and Homebrew). Run it again any time: what is done is not redone." "Fatto. Apri un nuovo terminale (PATH e Homebrew). Rilancialo quando vuoi: quello che e' fatto non si rifa'.")"
