#!/bin/bash
# login.sh — accessi guidati, uno alla volta: per ognuno controlla se e' gia' fatto (senza mostrare
# segreti) e lo salta; se no spiega in una riga a cosa serve e lancia il comando ufficiale. Token e
# password li scrivi tu nelle finestre o nelle domande dei programmi: mai sulla riga di comando.
#
# Sempre: GitHub (gh), git (nome ed email), chiave ssh, Claude Code, Codex, agy, Copilot CLI, Twingate
# (e il connector, se l'hai scelto nella sezione accesso-remoto), bridge Telegram/Discord.
# A richiesta (la risposta resta salvata): Azure, Railway, kubectl, VS Code Settings Sync, Chrome con
# l'estensione Claude in Chrome.
#
# Uso:  ./login.sh              tutti gli accessi che mancano
#       ./login.sh NOME...      solo quelli (gh git ssh claude codex agy copilot twingate bridge
#                               azure railway kubectl vscode chrome)
#       ./login.sh --elenco     solo lo stato, non cambia niente
#       ./login.sh --chiedi     richiede anche gli accessi facoltativi a cui avevi detto no
set -euo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/comune.sh
. "$QUI/lib/comune.sh"

TUTTI=(gh git ssh claude codex agy copilot twingate bridge azure railway kubectl vscode chrome)
FACOLTATIVI=" azure railway kubectl vscode chrome "
CLAUDE_IN_CHROME=https://chromewebstore.google.com/detail/claude/fcoeoabgfenejglbffodgkkbkcdhcgfn
SOLO_STATO=0
SCELTI=()

con_schermo() { [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; }
carica_nvm || true

# ---------- stato (0 = fatto; stampa un dettaglio senza segreti) ----------
stato_gh()      { ha gh && gh auth status >/dev/null 2>&1 && echo "account $(gh api user --jq .login 2>/dev/null || echo '?')"; }
stato_git()     { [ -n "$(git config --global user.name 2>/dev/null)" ] && [ -n "$(git config --global user.email 2>/dev/null)" ] && echo "$(git config --global user.name) <$(git config --global user.email)>"; }
stato_ssh()     { local k; for k in "$HOME"/.ssh/id_ed25519 "$HOME"/.ssh/id_ecdsa "$HOME"/.ssh/id_rsa; do [ -f "$k" ] && { echo "${k/#$HOME/\~}"; return 0; }; done; return 1; }
stato_claude()  { ha claude && [ "$(claude auth status --json 2>/dev/null | jq -r '.loggedIn' 2>/dev/null)" = true ] && echo "accesso fatto"; }
stato_codex()   { ha codex && codex login status >/dev/null 2>&1 && echo "accesso fatto"; }
# agy tiene le credenziali nel portachiavi del desktop o in un file: si chiede a lui (quota dell'account)
stato_agy()     { ha agy && { [ -s "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" ] || timeout 25 agy usage </dev/null >/dev/null 2>&1; } && echo "accesso fatto"; }
copilot_vero()  { ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; }
stato_copilot() {
    copilot_vero || return 1
    if grep -qs '"logged_in_users"' "$HOME/.copilot/config.json" || [ -n "${COPILOT_GITHUB_TOKEN:-}" ]; then
        echo "accesso fatto"
    else
        return 1
    fi
}
stato_twingate() { ha twingate && [ "$(twingate status 2>/dev/null)" = online ] && echo "online"; }
cartella_bridge() { echo "$CARTELLA_CODICE/agents-telegram-discord-bridge"; }
stato_bridge()  {
    local tg=no dc=no
    [ -s "$HOME/.config/agent-telegram/.env" ] && tg=si
    [ -s "$HOME/.config/agent-discord/.env" ] && dc=si
    [ "$tg" = si ] || [ "$dc" = si ] || return 1
    echo "Telegram $tg, Discord $dc"
}
stato_azure()   { ha az && az account show >/dev/null 2>&1 && echo "sottoscrizione $(az account show --query name -o tsv 2>/dev/null)"; }
stato_railway() { ha railway && railway whoami >/dev/null 2>&1 && echo "accesso fatto"; }
stato_kubectl() { ha kubectl && kubectl config current-context >/dev/null 2>&1 && echo "contesto $(kubectl config current-context 2>/dev/null)"; }
# VS Code e Chrome non dicono da fuori se l'accesso c'e': si chiede
stato_vscode()  { return 1; }
stato_chrome()  { return 1; }

# serve il programma per fare l'accesso?
presente() {
    case "$1" in
        gh) ha gh ;; git) ha git ;; ssh) ha ssh-keygen ;; claude) ha claude ;; codex) ha codex ;;
        agy) ha agy ;; copilot) copilot_vero ;; twingate) ha twingate ;; bridge) [ -d "$(cartella_bridge)" ] ;;
        azure) ha az ;; railway) ha railway ;; kubectl) ha kubectl ;; vscode) ha code ;;
        chrome) ha google-chrome ;;
    esac
}

descrizione() {
    case "$1" in
        gh) echo "GitHub CLI: clonare i repository, le pull request, gli strumenti personali" ;;
        git) echo "nome ed email nei commit" ;;
        ssh) echo "chiave ssh di questo PC (per GitHub e per entrare negli altri PC)" ;;
        claude) echo "Claude Code" ;;
        codex) echo "Codex CLI (account ChatGPT)" ;;
        agy) echo "agy, Antigravity CLI (account Google)" ;;
        copilot) echo "GitHub Copilot CLI (account GitHub con Copilot)" ;;
        twingate) echo "Twingate: rete privata per raggiungere i PC da fuori" ;;
        bridge) echo "bridge Telegram/Discord: parlare con gli agent dal telefono" ;;
        azure) echo "Azure CLI" ;;
        railway) echo "Railway CLI" ;;
        kubectl) echo "kubectl: cluster Kubernetes" ;;
        vscode) echo "VS Code: Settings Sync (impostazioni ed estensioni da un altro PC)" ;;
        chrome) echo "Chrome: accesso all'account ed estensione Claude in Chrome" ;;
    esac
}

# ---------- accessi ----------
login_gh() {
    local extra=()
    info "Accesso nel browser (o con il codice su un altro dispositivo). Permesso 'workflow' per modificare le GitHub Actions."
    # senza schermo non c'e' il portachiavi del desktop: il token va in ~/.config/gh/hosts.yml (solo tuo)
    con_schermo || extra=(--insecure-storage)
    gh auth login --web --hostname github.com --git-protocol https --scopes workflow ${extra[@]+"${extra[@]}"}
    gh auth setup-git
    info "Un secondo account (per esempio di lavoro): di nuovo gh auth login, poi gh auth switch per cambiare."
}

login_git() {
    local nome email suggerita="" r
    nome="$(git config --global user.name 2>/dev/null || true)"
    email="$(git config --global user.email 2>/dev/null || true)"
    if [ -z "$nome" ]; then
        nome="$(gh api user --jq '.name // empty' 2>/dev/null || true)"
        read -r -p "   Nome per i commit [${nome:-?}]: " r || r=""
        nome="${r:-$nome}"
        [ -n "$nome" ] && git config --global user.name "$nome"
    fi
    if [ -z "$email" ]; then
        # l'indirizzo "noreply" di GitHub: i commit pubblici non mostrano la tua email
        suggerita="$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"' 2>/dev/null || true)"
        read -r -p "   Email per i commit [${suggerita:-?}] (quella noreply di GitHub tiene privata la tua): " r || r=""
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
        info "Creo la chiave ed25519. La passphrase protegge la chiave se qualcuno copia il file (Invio = nessuna)."
        mkdir -p "$HOME/.ssh"
        chmod 700 "$HOME/.ssh"
        ssh-keygen -t ed25519 -C "$USER@$(hostname -s)" -f "$k"
    fi
    [ -f "$k.pub" ] || k="$(stato_ssh | sed "s|^~|$HOME|")"
    if stato_gh >/dev/null && [ -f "$k.pub" ] && ! chiave_su_github "$k.pub"; then
        if conferma "Aggiungere la chiave pubblica al tuo account GitHub (gh ssh-key add)?" S; then
            gh ssh-key add "$k.pub" --title "$(hostname -s)" 2>/dev/null || {
                info "Serve un permesso in piu' (admin:public_key): si apre di nuovo il browser."
                gh auth refresh -h github.com -s admin:public_key && gh ssh-key add "$k.pub" --title "$(hostname -s)"
            }
        fi
    fi
}

login_claude() {
    info "Si apre il browser (o un link da aprire altrove). Piu' account Claude: claude-account --login NOME."
    claude auth login
}

login_codex() {
    info "Accesso con un codice: apri il link anche da un altro dispositivo e scrivi il codice."
    codex login --device-auth
}

login_agy() {
    info "Si apre agy: segui l'accesso con l'account Google, poi esci con /exit (o Ctrl+C due volte)."
    agy || true
}

login_copilot() {
    info "Si apre Copilot CLI: scrivi /login e segui le istruzioni, poi esci con /exit."
    copilot || true
}

login_twingate() {
    # la rete scelta con "twingate setup" sta in /etc/twingate/network.conf (leggibile da tutti)
    if ! grep -qs . /etc/twingate/network.conf; then
        info "Prima configurazione (sudo): il nome della rete e' la parte prima di .twingate.com."
        sudo twingate setup
    fi
    # all'accensione parte da solo
    sudo twingate config autostart true >/dev/null 2>&1 || true
    info "Collegamento SENZA sudo: l'accesso arriva nel browser o come notifica."
    twingate start || true
    twingate status || true
}

connector_twingate() {
    [ "$(scelta accesso.connector)" = si ] || return 0
    ha twingate-connector && ha docker || return 0
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        ok "Connector Twingate gia' creato ($(docker ps -a --format '{{.Names}} {{.Status}}' | grep '^twingate-' | head -1))"
        return 0
    fi
    if ! docker info >/dev/null 2>&1; then
        avviso "Connector Twingate: Docker non risponde senza sudo. Esci e rientra (gruppo docker), poi ./login.sh twingate."
        return 0
    fi
    info "Connector Twingate: rete e token li copi dalla console di Twingate; i token non si vedono mentre li incolli."
    if conferma "Creare adesso il connector Twingate?" S; then
        twingate-connector crea || avviso "Connector non creato: riprova con twingate-connector crea"
    fi
}

login_bridge() {
    local d
    d="$(cartella_bridge)"
    info "Il token del bot lo incolli tu quando il bridge lo chiede, mai sulla riga di comando."
    if [ ! -s "$HOME/.config/agent-telegram/.env" ] && conferma "Configurare il bridge Telegram?" S; then
        (cd "$d" && bash ./setup.sh --lang it) || avviso "Bridge Telegram non configurato: (cd $d && ./setup.sh --lang it)"
    fi
    if [ ! -s "$HOME/.config/agent-discord/.env" ] && conferma "Configurare il bridge Discord?" N; then
        (cd "$d" && bash ./setup-discord.sh --lang it) || avviso "Bridge Discord non configurato: (cd $d && ./setup-discord.sh --lang it)"
    fi
}

login_azure() {
    if con_schermo; then az login; else az login --use-device-code; fi
}

login_railway() {
    if con_schermo; then railway login; else railway login --browserless; fi
}

login_kubectl() {
    info "kubectl legge ~/.kube/config. Per un cluster AKS: az aks get-credentials --resource-group GRUPPO --name CLUSTER"
    info "Per un altro cluster: copia il suo kubeconfig in ~/.kube/config (chmod 600 ~/.kube/config)."
}

login_vscode() {
    info "In VS Code: icona Account in basso a sinistra -> Backup and Sync Settings -> accesso con GitHub."
    if con_schermo && conferma "Aprire VS Code adesso?" S; then
        (code >/dev/null 2>&1 &)
    fi
}

login_chrome() {
    info "In Chrome: accesso all'account (icona in alto a destra), poi l'estensione Claude in Chrome dal Chrome Web Store."
    if con_schermo; then
        if conferma "Aprire Chrome sulla pagina dell'estensione?" S; then
            (google-chrome "$CLAUDE_IN_CHROME" >/dev/null 2>&1 &)
        fi
    else
        info "Qui non c'e' uno schermo: accendi il desktop remoto (desktop-remoto on), collegati e apri:"
        info "$CLAUDE_IN_CHROME"
    fi
}

# ---------- giro ----------
passo_login() {
    local n="$1" dettaglio
    if ! presente "$n"; then
        if [ "$SOLO_STATO" = 1 ]; then
            printf '   %-9s %s\n' "$n" "— non installato"
        elif [ ${#SCELTI[@]} -gt 0 ]; then
            info "$n: non installato su questo PC (./setup.sh)"
        fi
        return 0
    fi
    if dettaglio="$("stato_$n" 2>/dev/null)"; then
        if [ "$SOLO_STATO" = 1 ]; then printf '✅ %-9s %s\n' "$n" "$dettaglio"; else ok "$n: $dettaglio"; fi
        [ "$n" = twingate ] && [ "$SOLO_STATO" != 1 ] && connector_twingate
        return 0
    fi
    if [ "$SOLO_STATO" = 1 ]; then
        printf '⚠️ %-9s %s\n' "$n" "da fare — $(descrizione "$n")"
        return 0
    fi
    titolo "$n — $(descrizione "$n")"
    if [[ "$FACOLTATIVI" == *" $n "* ]] && [ ${#SCELTI[@]} -eq 0 ]; then
        chiedi_sn "login.$n" "Fare adesso questo accesso?" N || return 0
    fi
    set +e
    ( set -e; "login_$n" )
    local rc=$?
    set -e
    [ "$rc" -eq 0 ] || avviso "$n: non riuscito (codice $rc). Rilancia ./login.sh $n"
    [ "$n" = twingate ] && connector_twingate
    return 0
}

leggi_opzioni_comuni "$@"
for a in ${ARGOMENTI_RESTANTI[@]+"${ARGOMENTI_RESTANTI[@]}"}; do
    case "$a" in
        --elenco|--stato) SOLO_STATO=1 ;;
        -h|--help) awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
        -*) muori "Opzione sconosciuta: $a" ;;
        *) [[ " ${TUTTI[*]} " == *" $a "* ]] || muori "Accesso sconosciuto: $a (${TUTTI[*]})"
           SCELTI+=("$a") ;;
    esac
done
[ "$(id -u)" != 0 ] || muori "Non lanciarlo come root."
if [ "$SOLO_STATO" != 1 ] && [ ! -t 0 ]; then
    muori "Gli accessi vogliono un terminale (le domande e i browser): lancialo a mano."
fi

if [ "$SOLO_STATO" = 1 ]; then
    echo "🔑 Accessi (solo stato, nessuna modifica):"
else
    echo "🔑 Accessi guidati: quelli gia' fatti si saltano."
fi
for n in ${SCELTI[@]+"${SCELTI[@]}"}; do passo_login "$n"; done
if [ ${#SCELTI[@]} -eq 0 ]; then
    for n in "${TUTTI[@]}"; do passo_login "$n"; done
fi
[ "$SOLO_STATO" = 1 ] || echo "🏁 Accessi finiti. Stato: ./login.sh --elenco"
