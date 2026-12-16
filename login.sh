#!/bin/bash
# login.sh — accessi guidati, uno alla volta: per ognuno controlla se e' gia' fatto (senza mostrare
# segreti) e lo salta; se no spiega in una riga a cosa serve e lancia il comando ufficiale. Token e
# password li scrivi tu nelle finestre o nelle domande dei programmi: mai sulla riga di comando.
#
# Sempre: GitHub (gh), git (nome ed email), chiave ssh, Claude Code, Codex, agy, Copilot CLI, Twingate
# (e il connector, se l'hai scelto nella sezione remote-access), Tailscale (se installato), bridge
# Telegram/Discord.
# A richiesta (la risposta resta salvata): Azure, Railway, kubectl, VS Code Settings Sync, Chrome con
# l'estensione Claude in Chrome.
#
# Uso:  ./login.sh              tutti gli accessi che mancano
#       ./login.sh NOME...      solo quelli (gh git ssh claude codex agy copilot twingate tailscale
#                               bridge azure railway kubectl vscode chrome)
#       ./login.sh --list       solo lo stato, non cambia niente
#       ./login.sh --ask        richiede anche gli accessi facoltativi a cui avevi detto no
#       ./login.sh --lang en|it lingua dei messaggi (resta salvata)
set -euo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
. "$QUI/lib/common.sh"

TUTTI=(gh git ssh claude codex agy copilot twingate tailscale bridge azure railway kubectl vscode chrome)
FACOLTATIVI=" azure railway kubectl vscode chrome "
CLAUDE_IN_CHROME=https://chromewebstore.google.com/detail/claude/fcoeoabgfenejglbffodgkkbkcdhcgfn
SOLO_STATO=0
SCELTI=()

con_schermo() { [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; }
carica_nvm || true

uso() {
    if [ "$LINGUA" = it ]; then
        cat <<'EOF'
login.sh — accessi guidati, uno alla volta: quelli gia' fatti si saltano. Token e password li scrivi
tu nelle finestre o nelle domande dei programmi: mai sulla riga di comando.

Uso:  ./login.sh              tutti gli accessi che mancano
      ./login.sh NOME...      solo quelli (gh git ssh claude codex agy copilot twingate tailscale
                              bridge azure railway kubectl vscode chrome)
      ./login.sh --list       solo lo stato, non cambia niente
      ./login.sh --ask        richiede anche gli accessi facoltativi a cui avevi detto no
      ./login.sh --lang en|it lingua dei messaggi (resta salvata)

Facoltativi (chiesti una volta, la risposta resta salvata): azure railway kubectl vscode chrome.
EOF
    else
        cat <<'EOF'
login.sh — guided logins, one at a time: the ones already done are skipped. You type tokens and
passwords in the programs' windows or prompts: never on the command line.

Usage: ./login.sh              all the missing logins
       ./login.sh NAME...      only those (gh git ssh claude codex agy copilot twingate tailscale
                               bridge azure railway kubectl vscode chrome)
       ./login.sh --list       status only, changes nothing
       ./login.sh --ask        asks again for the optional logins you said no to
       ./login.sh --lang en|it language of the messages (saved)

Optional (asked once, the answer is saved): azure railway kubectl vscode chrome.
EOF
    fi
}

# ---------- stato (0 = fatto; stampa un dettaglio senza segreti) ----------
stato_gh()      { ha gh && gh auth status >/dev/null 2>&1 && echo "account $(gh api user --jq .login 2>/dev/null || echo '?')"; }
stato_git()     { [ -n "$(git config --global user.name 2>/dev/null)" ] && [ -n "$(git config --global user.email 2>/dev/null)" ] && echo "$(git config --global user.name) <$(git config --global user.email)>"; }
stato_ssh()     { local k; for k in "$HOME"/.ssh/id_ed25519 "$HOME"/.ssh/id_ecdsa "$HOME"/.ssh/id_rsa; do [ -f "$k" ] && { echo "${k/#$HOME/\~}"; return 0; }; done; return 1; }
stato_claude()  { ha claude && [ "$(claude auth status --json 2>/dev/null | jq -r '.loggedIn' 2>/dev/null)" = true ] && t "logged in" "accesso fatto"; }
stato_codex()   { ha codex && codex login status >/dev/null 2>&1 && t "logged in" "accesso fatto"; }
# agy tiene le credenziali nel portachiavi del desktop o in un file: si chiede a lui (quota dell'account)
stato_agy()     { ha agy && { [ -s "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" ] || timeout 25 agy usage </dev/null >/dev/null 2>&1; } && t "logged in" "accesso fatto"; }
copilot_vero()  { ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; }
stato_copilot() {
    copilot_vero || return 1
    if grep -qs '"logged_in_users"' "$HOME/.copilot/config.json" || [ -n "${COPILOT_GITHUB_TOKEN:-}" ]; then
        t "logged in" "accesso fatto"
    else
        return 1
    fi
}
# online, or the network set up (it connects when a remote PC is opened)
stato_twingate() {
    ha twingate || return 1
    if [ "$(twingate status 2>/dev/null)" = online ]; then
        echo online
    elif grep -qs . /etc/twingate/network.conf; then
        t "network $(head -c 60 /etc/twingate/network.conf), connects when needed" "rete $(head -c 60 /etc/twingate/network.conf), si collega quando serve"
    else
        return 1
    fi
}
# grep senza -q: con pipefail, un grep che esce prima farebbe fallire tailscale (SIGPIPE)
stato_tailscale() {
    ha tailscale || return 1
    if tailscale status --json 2>/dev/null | grep '"BackendState": *"Running"' >/dev/null; then
        t connected collegato
    elif tailscale status --json 2>/dev/null | grep '"BackendState": *"Stopped"' >/dev/null; then
        t "logged in, off until needed" "accesso fatto, spento finche' serve"
    else
        return 1
    fi
}
cartella_bridge() { echo "$CARTELLA_CODICE/agents-telegram-discord-bridge"; }
stato_bridge()  {
    local tg=no dc=no
    [ -s "$HOME/.config/agent-telegram/.env" ] && tg=si
    [ -s "$HOME/.config/agent-discord/.env" ] && dc=si
    [ "$tg" = si ] || [ "$dc" = si ] || return 1
    echo "Telegram $(si_no "$tg"), Discord $(si_no "$dc")"
}
stato_azure()   { ha az && az account show >/dev/null 2>&1 && echo "$(t subscription sottoscrizione) $(az account show --query name -o tsv 2>/dev/null)"; }
stato_railway() { ha railway && railway whoami >/dev/null 2>&1 && t "logged in" "accesso fatto"; }
stato_kubectl() { ha kubectl && kubectl config current-context >/dev/null 2>&1 && echo "$(t context contesto) $(kubectl config current-context 2>/dev/null)"; }
# VS Code e Chrome non dicono da fuori se l'accesso c'e': si chiede
stato_vscode()  { return 1; }
stato_chrome()  { return 1; }

# serve il programma per fare l'accesso?
presente() {
    case "$1" in
        gh) ha gh ;; git) ha git ;; ssh) ha ssh-keygen ;; claude) ha claude ;; codex) ha codex ;;
        agy) ha agy ;; copilot) copilot_vero ;; twingate) ha twingate ;; tailscale) ha tailscale ;;
        bridge) [ -d "$(cartella_bridge)" ] ;;
        azure) ha az ;; railway) ha railway ;; kubectl) ha kubectl ;; vscode) ha code ;;
        chrome) ha google-chrome ;;
    esac
}

descrizione() {
    case "$1" in
        gh) t "GitHub CLI: cloning the repositories, pull requests, the personal tools" \
              "GitHub CLI: clonare i repository, le pull request, gli strumenti personali" ;;
        git) t "name and email in the commits" "nome ed email nei commit" ;;
        ssh) t "ssh key of this PC (for GitHub and to get into the other PCs)" \
               "chiave ssh di questo PC (per GitHub e per entrare negli altri PC)" ;;
        claude) t "Claude Code" ;;
        codex) t "Codex CLI (ChatGPT account)" "Codex CLI (account ChatGPT)" ;;
        agy) t "agy, Antigravity CLI (Google account)" "agy, Antigravity CLI (account Google)" ;;
        copilot) t "GitHub Copilot CLI (GitHub account with Copilot)" "GitHub Copilot CLI (account GitHub con Copilot)" ;;
        twingate) t "Twingate: private network to reach the PCs from outside" \
                    "Twingate: rete privata per raggiungere i PC da fuori" ;;
        tailscale) t "Tailscale: private network to reach the PCs from outside" \
                     "Tailscale: rete privata per raggiungere i PC da fuori" ;;
        bridge) t "Telegram/Discord bridge: talking to the agents from the phone" \
                  "bridge Telegram/Discord: parlare con gli agent dal telefono" ;;
        azure) t "Azure CLI" ;;
        railway) t "Railway CLI" ;;
        kubectl) t "kubectl: Kubernetes clusters" "kubectl: cluster Kubernetes" ;;
        vscode) t "VS Code: Settings Sync (settings and extensions from another PC)" \
                  "VS Code: Settings Sync (impostazioni ed estensioni da un altro PC)" ;;
        chrome) t "Chrome: account login and the Claude in Chrome extension" \
                  "Chrome: accesso all'account ed estensione Claude in Chrome" ;;
    esac
}

# ---------- accessi ----------
login_gh() {
    local extra=()
    info "Login in the browser (or with the code on another device). 'workflow' permission to change the GitHub Actions." \
         "Accesso nel browser (o con il codice su un altro dispositivo). Permesso 'workflow' per modificare le GitHub Actions."
    # senza schermo non c'e' il portachiavi del desktop: il token va in ~/.config/gh/hosts.yml (solo tuo)
    con_schermo || extra=(--insecure-storage)
    gh auth login --web --hostname github.com --git-protocol https --scopes workflow ${extra[@]+"${extra[@]}"}
    gh auth setup-git
    info "A second account (for example for work): gh auth login again, then gh auth switch to change." \
         "Un secondo account (per esempio di lavoro): di nuovo gh auth login, poi gh auth switch per cambiare."
}

login_git() {
    local nome email suggerita="" r
    nome="$(git config --global user.name 2>/dev/null || true)"
    email="$(git config --global user.email 2>/dev/null || true)"
    if [ -z "$nome" ]; then
        nome="$(gh api user --jq '.name // empty' 2>/dev/null || true)"
        read -r -p "   $(t "Name for the commits" "Nome per i commit") [${nome:-?}]: " r || r=""
        nome="${r:-$nome}"
        [ -n "$nome" ] && git config --global user.name "$nome"
    fi
    if [ -z "$email" ]; then
        # l'indirizzo "noreply" di GitHub: i commit pubblici non mostrano la tua email
        suggerita="$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"' 2>/dev/null || true)"
        read -r -p "   $(t "Email for the commits" "Email per i commit") [${suggerita:-?}] $(t "(the GitHub noreply one keeps yours private)" "(quella noreply di GitHub tiene privata la tua)"): " r || r=""
        email="${r:-$suggerita}"
        [ -n "$email" ] && git config --global user.email "$email"
    fi
    git config --global init.defaultBranch main
}

# la chiave pubblica e' gia' sul tuo account GitHub?
chiave_su_github() {
    local corpo
    corpo="$(awk '{print $2}' "$1")"
    gh ssh-key list 2>/dev/null | grep -F "$corpo" >/dev/null
}

login_ssh() {
    local k="$HOME/.ssh/id_ed25519"
    if ! stato_ssh >/dev/null; then
        info "Creating the ed25519 key. The passphrase protects the key if someone copies the file (Enter = none)." \
             "Creo la chiave ed25519. La passphrase protegge la chiave se qualcuno copia il file (Invio = nessuna)."
        mkdir -p "$HOME/.ssh"
        chmod 700 "$HOME/.ssh"
        ssh-keygen -t ed25519 -C "$USER@$(hostname -s)" -f "$k"
    fi
    [ -f "$k.pub" ] || k="$(stato_ssh | sed "s|^~|$HOME|")"
    if stato_gh >/dev/null && [ -f "$k.pub" ] && ! chiave_su_github "$k.pub"; then
        if conferma "Add the public key to your GitHub account (gh ssh-key add)?" \
                    "Aggiungere la chiave pubblica al tuo account GitHub (gh ssh-key add)?" S; then
            gh ssh-key add "$k.pub" --title "$(hostname -s)" 2>/dev/null || {
                info "One more permission is needed (admin:public_key): the browser opens again." \
                     "Serve un permesso in piu' (admin:public_key): si apre di nuovo il browser."
                gh auth refresh -h github.com -s admin:public_key && gh ssh-key add "$k.pub" --title "$(hostname -s)"
            }
        fi
    fi
}

login_claude() {
    info "The browser opens (or a link to open elsewhere). More Claude accounts: claude-account --login NAME." \
         "Si apre il browser (o un link da aprire altrove). Piu' account Claude: claude-account --login NOME."
    claude auth login
}

login_codex() {
    info "Login with a code: open the link, also from another device, and type the code." \
         "Accesso con un codice: apri il link anche da un altro dispositivo e scrivi il codice."
    codex login --device-auth
}

login_agy() {
    info "agy opens: follow the login with the Google account, then quit with /exit (or Ctrl+C twice)." \
         "Si apre agy: segui l'accesso con l'account Google, poi esci con /exit (o Ctrl+C due volte)."
    agy || true
}

login_copilot() {
    info "Copilot CLI opens: type /login and follow the instructions, then quit with /exit." \
         "Si apre Copilot CLI: scrivi /login e segui le istruzioni, poi esci con /exit."
    copilot || true
}

login_twingate() {
    # la rete scelta con "twingate setup" sta in /etc/twingate/network.conf (leggibile da tutti)
    if ! grep -qs . /etc/twingate/network.conf; then
        info "First setup (sudo): the network name is the part before .twingate.com." \
             "Prima configurazione (sudo): il nome della rete e' la parte prima di .twingate.com."
        sudo twingate setup
    fi
    # not at boot: the client is the way OUT to the other PCs, a Remote PCs icon turns it on
    sudo twingate config autostart false >/dev/null 2>&1 || true
    info "Connecting WITHOUT sudo: the login arrives in the browser or as a notification." \
         "Collegamento SENZA sudo: l'accesso arriva nel browser o come notifica."
    twingate start || true
    twingate status || true
    info "At boot Twingate stays off: it connects when you open a remote PC (or with twingate start)." \
         "All'avvio Twingate resta spento: si collega quando apri un PC remoto (o con twingate start)."
}

login_tailscale() {
    info "The login happens in the browser (the link appears below); --operator lets you run tailscale up/down without sudo later." \
         "L'accesso si fa nel browser (il link compare qui sotto); --operator permette poi tailscale up/down senza sudo."
    info "For a PC that stays at home: disable key expiry for it in the Tailscale admin console, otherwise it asks to log in again from time to time." \
         "Per un PC che resta a casa: disattiva la scadenza della chiave (Disable key expiry) nella console di amministrazione di Tailscale, se no ogni tanto chiede di rifare l'accesso."
    sudo tailscale up --operator="$USER" || true
    tailscale status || true
    if [ "$(scelta accesso.tailscale-raggiungibile)" = no ]; then
        info "At boot Tailscale stays off: it turns on when you open a remote PC (or with tailscale up)." \
             "All'avvio Tailscale resta spento: si accende quando apri un PC remoto (o con tailscale up)."
    fi
}

connector_twingate() {
    local c
    [ "$(scelta accesso.connector)" = si ] || return 0
    ha twingate-connector && ha docker || return 0
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        c="$(docker ps -a --format '{{.Names}} {{.Status}}' | grep '^twingate-' | head -1)"
        ok "Twingate connector already created ($c)" "Connector Twingate gia' creato ($c)"
        return 0
    fi
    if ! docker info >/dev/null 2>&1; then
        avviso "Twingate connector: Docker does not answer without sudo. Log out and back in (docker group), then ./login.sh twingate." \
               "Connector Twingate: Docker non risponde senza sudo. Esci e rientra (gruppo docker), poi ./login.sh twingate."
        return 0
    fi
    info "Twingate connector: you copy the network and the tokens from the Twingate console; the tokens are hidden while you paste them." \
         "Connector Twingate: rete e token li copi dalla console di Twingate; i token non si vedono mentre li incolli."
    if conferma "Create the Twingate connector now (twingate-connector create)?" \
                "Creare adesso il connector Twingate (twingate-connector create)?" S; then
        twingate-connector create || avviso "Connector not created: try again with twingate-connector create" \
                                            "Connector non creato: riprova con twingate-connector create"
    fi
}

login_bridge() {
    local d
    d="$(cartella_bridge)"
    info "You paste the bot token when the bridge asks for it, never on the command line." \
         "Il token del bot lo incolli tu quando il bridge lo chiede, mai sulla riga di comando."
    if [ ! -s "$HOME/.config/agent-telegram/.env" ] && conferma "Set up the Telegram bridge?" "Configurare il bridge Telegram?" S; then
        (cd "$d" && bash ./setup.sh --lang "$LINGUA") \
            || avviso "Telegram bridge not set up: (cd $d && ./setup.sh --lang $LINGUA)" \
                      "Bridge Telegram non configurato: (cd $d && ./setup.sh --lang $LINGUA)"
    fi
    if [ ! -s "$HOME/.config/agent-discord/.env" ] && conferma "Set up the Discord bridge?" "Configurare il bridge Discord?" N; then
        (cd "$d" && bash ./setup-discord.sh --lang "$LINGUA") \
            || avviso "Discord bridge not set up: (cd $d && ./setup-discord.sh --lang $LINGUA)" \
                      "Bridge Discord non configurato: (cd $d && ./setup-discord.sh --lang $LINGUA)"
    fi
}

login_azure() {
    if con_schermo; then az login; else az login --use-device-code; fi
}

login_railway() {
    if con_schermo; then railway login; else railway login --browserless; fi
}

login_kubectl() {
    info "kubectl reads ~/.kube/config. For an AKS cluster: az aks get-credentials --resource-group GROUP --name CLUSTER" \
         "kubectl legge ~/.kube/config. Per un cluster AKS: az aks get-credentials --resource-group GRUPPO --name CLUSTER"
    info "For another cluster: copy its kubeconfig to ~/.kube/config (chmod 600 ~/.kube/config)." \
         "Per un altro cluster: copia il suo kubeconfig in ~/.kube/config (chmod 600 ~/.kube/config)."
}

login_vscode() {
    info "In VS Code: Accounts icon at the bottom left -> Backup and Sync Settings -> sign in with GitHub." \
         "In VS Code: icona Account in basso a sinistra -> Backup and Sync Settings -> accesso con GitHub."
    if con_schermo && conferma "Open VS Code now?" "Aprire VS Code adesso?" S; then
        (code >/dev/null 2>&1 &)
    fi
}

login_chrome() {
    info "In Chrome: sign in to the account (icon at the top right), then the Claude in Chrome extension from the Chrome Web Store." \
         "In Chrome: accesso all'account (icona in alto a destra), poi l'estensione Claude in Chrome dal Chrome Web Store."
    if con_schermo; then
        if conferma "Open Chrome on the extension page?" "Aprire Chrome sulla pagina dell'estensione?" S; then
            (google-chrome "$CLAUDE_IN_CHROME" >/dev/null 2>&1 &)
        fi
    else
        info "There is no screen here: turn on the remote desktop (remote-desktop on), connect and open:" \
             "Qui non c'e' uno schermo: accendi il desktop remoto (remote-desktop on), collegati e apri:"
        info "$CLAUDE_IN_CHROME"
    fi
}

# ---------- giro ----------
passo_login() {
    local n="$1" dettaglio
    if ! presente "$n"; then
        if [ "$SOLO_STATO" = 1 ]; then
            printf '   %-9s %s\n' "$n" "— $(t "not installed" "non installato")"
        elif [ ${#SCELTI[@]} -gt 0 ]; then
            info "$n: not installed on this PC (./setup.sh)" "$n: non installato su questo PC (./setup.sh)"
        fi
        return 0
    fi
    if dettaglio="$("stato_$n" 2>/dev/null)"; then
        if [ "$SOLO_STATO" = 1 ]; then printf '✅ %-9s %s\n' "$n" "$dettaglio"; else ok "$n: $dettaglio"; fi
        [ "$n" = twingate ] && [ "$SOLO_STATO" != 1 ] && connector_twingate
        return 0
    fi
    if [ "$SOLO_STATO" = 1 ]; then
        printf '⚠️ %-9s %s\n' "$n" "$(t "to do" "da fare") — $(descrizione "$n")"
        return 0
    fi
    titolo "$n — $(descrizione "$n")"
    if [[ "$FACOLTATIVI" == *" $n "* ]] && [ ${#SCELTI[@]} -eq 0 ]; then
        chiedi_sn "login.$n" "Do this login now?" "Fare adesso questo accesso?" N || return 0
    fi
    set +e
    ( set -e; "login_$n" )
    local rc=$?
    set -e
    [ "$rc" -eq 0 ] || avviso "$n: did not work (code $rc). Run ./login.sh $n again" \
                              "$n: non riuscito (codice $rc). Rilancia ./login.sh $n"
    [ "$n" = twingate ] && connector_twingate
    return 0
}

leggi_opzioni_comuni "$@"
for a in ${ARGOMENTI_RESTANTI[@]+"${ARGOMENTI_RESTANTI[@]}"}; do
    case "$a" in
        --list) SOLO_STATO=1 ;;
        -h|--help) uso; exit 0 ;;
        -*) muori "Unknown option: $a" "Opzione sconosciuta: $a" ;;
        *) [[ " ${TUTTI[*]} " == *" $a "* ]] || muori "Unknown login: $a (${TUTTI[*]})" "Accesso sconosciuto: $a (${TUTTI[*]})"
           SCELTI+=("$a") ;;
    esac
done
[ "$(id -u)" != 0 ] || muori "Do not run it as root." "Non lanciarlo come root."
if [ "$SOLO_STATO" != 1 ] && [ ! -t 0 ]; then
    muori "The logins need a terminal (the questions and the browsers): run it by hand." \
          "Gli accessi vogliono un terminale (le domande e i browser): lancialo a mano."
fi

if [ "$SOLO_STATO" = 1 ]; then
    echo "🔑 $(t "Logins (status only, no changes):" "Accessi (solo stato, nessuna modifica):")"
else
    echo "🔑 $(t "Guided logins: the ones already done are skipped." "Accessi guidati: quelli gia' fatti si saltano.")"
fi
for n in ${SCELTI[@]+"${SCELTI[@]}"}; do passo_login "$n"; done
if [ ${#SCELTI[@]} -eq 0 ]; then
    for n in "${TUTTI[@]}"; do passo_login "$n"; done
fi
[ "$SOLO_STATO" = 1 ] || echo "🏁 $(t "Logins done. Status: ./login.sh --list" "Accessi finiti. Stato: ./login.sh --list")"
