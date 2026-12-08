#!/bin/bash
# lib/comune.sh — funzioni comuni di agents-linux-setup: messaggi, domande con le scelte salvate, sudo,
# pacchetti e repository apt, Flathub, Node (nvm), rilevamento di distribuzione, desktop e ruolo.
# Si carica con "." da setup.sh, login.sh, verifica.sh, aggiorna.sh e dalle sezioni; non fa niente da solo.
#
# Variabili che si possono cambiare dall'ambiente:
#   GITHUB_PROPRIETARIO    account GitHub degli strumenti personali (predefinito andrea-barbato)
#   CARTELLA_CODICE        dove clonarli (predefinita ~/coding/<proprietario>)
#   LINUX_SETUP_OS_RELEASE un altro file al posto di /etc/os-release (solo per le prove)

# Le variabili globali qui sotto le usano gli script che caricano questo file.
# shellcheck disable=SC2034
# caricato una volta sola
[ -n "${LINUX_SETUP_LIB:-}" ] && return 0
LINUX_SETUP_LIB=1

LINUX_SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup"
SCELTE="$CONFIG_DIR/scelte"
OS_RELEASE="${LINUX_SETUP_OS_RELEASE:-/etc/os-release}"
GITHUB_PROPRIETARIO="${GITHUB_PROPRIETARIO:-andrea-barbato}"
CARTELLA_CODICE="${CARTELLA_CODICE:-$HOME/coding/$GITHUB_PROPRIETARIO}"
# gli strumenti per agenti della sezione agenti (repository di GITHUB_PROPRIETARIO); un altro elenco con
# STRUMENTI_PERSONALI_LISTA="nome1 nome2", per esempio da dopo.sh o dall'ambiente
read -r -a STRUMENTI_PERSONALI <<< "${STRUMENTI_PERSONALI_LISTA:-agents-telegram-discord-bridge agents-account-switcher agents-codex-autoresume agents-chat-port agents-chat-search}"
KEYRINGS=/etc/apt/keyrings
NVM_VERSIONE=v0.40.3

# opzioni comuni (le imposta leggi_opzioni_comuni o lo script che carica questo file)
CHIEDI_DI_NUOVO="${CHIEDI_DI_NUOVO:-0}"
PREDEFINITE="${PREDEFINITE:-0}"
SENZA_SUDO="${SENZA_SUDO:-0}"
RUOLO="${RUOLO:-}"
SUDO_OK=0

export PATH="$HOME/.local/bin:$PATH"
# USER manca in alcuni ambienti (cron, container, servizi): si ricava dall'utente vero
USER="${USER:-$(id -un 2>/dev/null || id -u)}"
export USER

# ---------- messaggi ----------
ok()     { echo "✅ $*"; }
info()   { echo "ℹ️  $*"; }
avviso() { echo "⚠️ $*"; }
errore() { echo "❌ $*" >&2; }
muori()  { errore "$*"; exit 1; }
titolo() { echo; echo "━━━ $* ━━━"; }
passo()  { echo "▶ $*"; }
ha()     { command -v "$1" >/dev/null 2>&1; }

# ---------- stato della corsa ----------
# File temporanei: le sezioni girano in una subshell e da li' aggiornano riepilogo, cose da fare e
# comandi per l'admin.
inizia_stato() {
    [ -n "${STATO_DIR:-}" ] && [ -d "$STATO_DIR" ] && return 0
    STATO_DIR="$(mktemp -d "${TMPDIR:-/tmp}/agents-linux-setup.XXXXXX")"
    export STATO_DIR
    trap 'fine_corsa' EXIT
}

fine_corsa() {
    [ -n "${SUDO_VIVO_PID:-}" ] && kill "$SUDO_VIVO_PID" 2>/dev/null
    [ -n "${STATO_DIR:-}" ] && rm -rf "$STATO_DIR"
    return 0
}

# una riga per il riepilogo finale
annota()   { echo "$*" >> "$STATO_DIR/riepilogo"; }
# una cosa che resta da fare a mano (riavvio, accesso da rifare, ...)
da_fare()  { grep -qxF -- "$*" "$STATO_DIR/da-fare" 2>/dev/null || echo "$*" >> "$STATO_DIR/da-fare"; }
# un comando che deve lanciare l'admin (PC senza sudo)
per_admin() { grep -qxF -- "$*" "$STATO_DIR/admin" 2>/dev/null || echo "$*" >> "$STATO_DIR/admin"; }

stampa_da_fare_e_admin() {
    if [ -s "$STATO_DIR/da-fare" ]; then
        echo
        echo "📌 Da fare a mano:"
        sed 's/^/   - /' "$STATO_DIR/da-fare"
    fi
    if [ -s "$STATO_DIR/admin" ]; then
        echo
        echo "🧑‍🔧 Qui non c'e' sudo. Comandi da mandare a chi amministra il PC (poi rilancia lo setup):"
        echo "------------------------------------------------"
        cat "$STATO_DIR/admin"
        echo "------------------------------------------------"
    fi
}

# ---------- opzioni comuni ----------
# Legge --chiedi, --predefinite, --senza-sudo e --ruolo; il resto finisce in ARGOMENTI_RESTANTI.
leggi_opzioni_comuni() {
    ARGOMENTI_RESTANTI=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --chiedi) CHIEDI_DI_NUOVO=1 ;;
            --predefinite) PREDEFINITE=1 ;;
            --senza-sudo) SENZA_SUDO=1 ;;
            --ruolo) RUOLO="${2:-}"; shift
                     case "$RUOLO" in pc|server) ;; *) muori "--ruolo vuole pc o server" ;; esac ;;
            *) ARGOMENTI_RESTANTI+=("$1") ;;
        esac
        shift
    done
}

# ---------- scelte salvate ----------
# ~/.config/agents-linux-setup/scelte: una riga chiave=valore per ogni risposta data. Con --chiedi si
# richiede tutto (la risposta salvata diventa la predefinita).
scelta() {
    [ -f "$SCELTE" ] || return 0
    grep -m1 "^$1=" "$SCELTE" 2>/dev/null | cut -d= -f2- || true
}

salva_scelta() {
    local tmp
    mkdir -p "$CONFIG_DIR"
    tmp="$(mktemp "$CONFIG_DIR/.scelte.XXXXXX")"
    { grep -v "^$1=" "$SCELTE" 2>/dev/null || true; echo "$1=$2"; } > "$tmp"
    mv "$tmp" "$SCELTE"
}

interattivo() { [ "$PREDEFINITE" != 1 ] && [ -t 0 ]; }

# chiedi_sn CHIAVE "domanda" S|N — 0 se la risposta e' si'. La risposta viene salvata.
chiedi_sn() {
    local chiave="$1" domanda="$2" def="${3:-S}" salvata risposta
    salvata="$(scelta "$chiave")"
    if [ -n "$salvata" ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then
        echo "   $domanda → $salvata (scelta salvata)"
        [ "$salvata" = si ]
        return
    fi
    case "$salvata" in si) def=S ;; no) def=N ;; esac
    if ! interattivo; then
        # con --predefinite la predefinita diventa la scelta (verifica.sh la ritrova); senza terminale no
        if [ "$PREDEFINITE" = 1 ]; then
            if [ "$def" = S ]; then salva_scelta "$chiave" si; else salva_scelta "$chiave" no; fi
        fi
        [ "$def" = S ]
        return
    fi
    if [ "$def" = S ]; then
        read -r -p "❓ $domanda [S/n] " risposta || risposta=""
        case "$risposta" in [nN]*) risposta=no ;; *) risposta=si ;; esac
    else
        read -r -p "❓ $domanda [s/N] " risposta || risposta=""
        case "$risposta" in [sSyY]*) risposta=si ;; *) risposta=no ;; esac
    fi
    salva_scelta "$chiave" "$risposta"
    [ "$risposta" = si ]
}

# chiedi_tra CHIAVE "domanda" PREDEFINITA opzione1 opzione2 ... — la scelta va in RISPOSTA.
chiedi_tra() {
    local chiave="$1" domanda="$2" def="$3" salvata r i o
    shift 3
    salvata="$(scelta "$chiave")"
    if [ -n "$salvata" ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then
        echo "   $domanda → $salvata (scelta salvata)"
        RISPOSTA="$salvata"
        return 0
    fi
    [ -n "$salvata" ] && def="$salvata"
    if ! interattivo; then
        RISPOSTA="$def"
        [ "$PREDEFINITE" = 1 ] && salva_scelta "$chiave" "$def"
        return 0
    fi
    while true; do
        echo "❓ $domanda"
        i=1
        for o in "$@"; do
            if [ "$o" = "$def" ]; then echo "   $i) $o  (predefinita)"; else echo "   $i) $o"; fi
            i=$((i + 1))
        done
        read -r -p "   Numero o nome [Invio = $def]: " r || r=""
        [ -z "$r" ] && r="$def"
        i=1
        for o in "$@"; do
            if [ "$r" = "$o" ] || [ "$r" = "$i" ]; then
                RISPOSTA="$o"
                salva_scelta "$chiave" "$o"
                return 0
            fi
            i=$((i + 1))
        done
        avviso "Risposta non valida: $r"
    done
}

# domanda di un momento, non salvata
conferma() {  # $1 domanda, $2 S|N
    local r
    interattivo || { [ "${2:-S}" = S ]; return; }
    if [ "${2:-S}" = S ]; then
        read -r -p "❓ $1 [S/n] " r || r=""
        case "$r" in [nN]*) return 1 ;; *) return 0 ;; esac
    fi
    read -r -p "❓ $1 [s/N] " r || r=""
    case "$r" in [sSyY]*) return 0 ;; *) return 1 ;; esac
}

# ---------- distribuzione ----------
# Base Ubuntu dai campi di /etc/os-release: UBUNTU_CODENAME c'e' su Ubuntu e derivate (Xubuntu, Mint,
# Pop!_OS, ...). Imposta DISTRO_ID, DISTRO_NOME, BASE_CODENAME, BASE_VERSIONE, BASE_LTS, ARCH.
rileva_distro() {
    local d_id d_like d_ver d_ucn d_vcn d_nome
    [ -r "$OS_RELEASE" ] || muori "Non trovo $OS_RELEASE: distribuzione sconosciuta."
    # letto in una subshell, cosi' le sue variabili non finiscono qui
    eval "$(
        # shellcheck disable=SC1090
        . "$OS_RELEASE"
        printf 'd_id=%q d_like=%q d_ver=%q d_ucn=%q d_vcn=%q d_nome=%q\n' \
            "${ID:-}" "${ID_LIKE:-}" "${VERSION_ID:-}" "${UBUNTU_CODENAME:-}" "${VERSION_CODENAME:-}" "${PRETTY_NAME:-${NAME:-?}}"
    )"
    DISTRO_ID="$d_id"
    DISTRO_NOME="$d_nome"
    if [ "$d_id" = ubuntu ]; then
        BASE_CODENAME="${d_ucn:-$d_vcn}"
    elif [ -n "$d_ucn" ] && [[ " $d_like " == *" ubuntu "* ]]; then
        BASE_CODENAME="$d_ucn"
    elif [ "$d_id" = debian ] || [[ " $d_like " == *" debian "* ]]; then
        muori "$d_nome: Debian e le derivate che non partono da Ubuntu (per esempio LMDE) non sono ancora supportate. Servono Ubuntu 22.04, 24.04, 26.04 o una derivata (Xubuntu, Linux Mint 21/22, ...)."
    else
        muori "$d_nome non e' supportata: servono Ubuntu 22.04, 24.04, 26.04 o una derivata."
    fi
    BASE_LTS=1
    case "$BASE_CODENAME" in
        jammy) BASE_VERSIONE=22.04 ;;
        noble) BASE_VERSIONE=24.04 ;;
        resolute) BASE_VERSIONE=26.04 ;;
        *) BASE_LTS=0
           if [ "$d_id" = ubuntu ]; then BASE_VERSIONE="$d_ver"; else BASE_VERSIONE="?"; fi
           avviso "$d_nome (base $BASE_CODENAME): gli script sono pensati per le LTS 22.04, 24.04 e 26.04. Provo lo stesso." ;;
    esac
    ARCH="$(dpkg --print-architecture 2>/dev/null || echo "?")"
}

# ---------- desktop ----------
# Desktop della sessione grafica di adesso (vuoto da ssh o senza grafica)
desktop_sessione() { echo "${XDG_CURRENT_DESKTOP:-}"; }
in_sessione_xfce() { [ -n "${DISPLAY:-}" ] && [[ ":${XDG_CURRENT_DESKTOP:-}:" == *:XFCE:* ]]; }
ha_xfce()          { [ -f /usr/share/xsessions/xfce.desktop ] || ha xfce4-session; }
# desktop installati, per i messaggi e per scegliere le impostazioni giuste
desktop_installati() {
    local d=()
    ha_xfce && d+=(XFCE)
    ha gnome-shell && d+=(GNOME)
    ha cinnamon-session && d+=(Cinnamon)
    ha mate-session && d+=(MATE)
    ha plasmashell && d+=(KDE)
    echo "${d[*]:-nessuno}"
}
grafica_predefinita() { [ "$(systemctl get-default 2>/dev/null)" = graphical.target ]; }

# ---------- ruolo ----------
# pc: portatile o fisso usato davanti, con desktop. server: senza schermo, raggiunto con Twingate.
rileva_ruolo() {
    local def=server
    if [ -n "$RUOLO" ]; then
        salva_scelta ruolo "$RUOLO"
        return 0
    fi
    grafica_predefinita && def=pc
    if [ -z "$(scelta ruolo)" ] || [ "$CHIEDI_DI_NUOVO" = 1 ]; then
        info "Ruolo: pc = portatile o fisso con il desktop, usato davanti; server = senza schermo, raggiunto da remoto."
    fi
    chiedi_tra ruolo "Che ruolo ha questo PC? (avvio grafico: $(grafica_predefinita && echo si || echo no))" "$def" pc server
    RUOLO="$RISPOSTA"
}

# ---------- sudo ----------
# SUDO_OK=1 se si puo' usare sudo. Senza sudo le sezioni fanno solo la parte nella home e scrivono i
# comandi per l'admin.
prepara_sudo() {
    SUDO_OK=0
    if [ "$SENZA_SUDO" = 1 ]; then
        info "Modalita' senza sudo (--senza-sudo): solo la parte nella home, il resto lo fa l'admin."
        return 0
    fi
    if sudo -n true 2>/dev/null; then
        SUDO_OK=1
    elif id -nG 2>/dev/null | grep -wE 'sudo|admin|wheel' >/dev/null; then
        if [ -t 0 ]; then
            info "Serve la password di sudo (una volta: poi resta valida finche' lo script lavora)."
            sudo -v && SUDO_OK=1
        else
            avviso "Nessun terminale per la password di sudo: proseguo senza sudo."
        fi
    else
        info "$USER non e' tra gli amministratori: solo la parte nella home, il resto lo fa l'admin."
    fi
    if [ "$SUDO_OK" = 1 ] && [ -z "${SUDO_VIVO_PID:-}" ]; then
        # tiene viva la password durante gli apt lunghi
        ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
        SUDO_VIVO_PID=$!
    fi
    export SUDO_OK
}

# ---------- pacchetti ----------
installato() { dpkg-query -W -f='${Status}\n' "$1" 2>/dev/null | grep 'install ok installed' >/dev/null; }
esiste_pacchetto() { LC_ALL=C apt-cache policy "$1" 2>/dev/null | grep 'Candidate: [^(]' >/dev/null; }

apt_update() {
    [ -f "$STATO_DIR/apt-aggiornato" ] && return 0
    sudo apt-get update -q && touch "$STATO_DIR/apt-aggiornato"
}

# installa_pacchetti PACCHETTO... — installa solo quelli che mancano. Senza sudo li passa all'admin.
installa_pacchetti() {
    local mancanti=() p
    for p in "$@"; do installato "$p" || mancanti+=("$p"); done
    [ ${#mancanti[@]} -eq 0 ] && return 0
    if [ "$SUDO_OK" != 1 ]; then
        avviso "Mancano ${mancanti[*]}: li installa l'admin (comando nel riepilogo)."
        # solo quelli non ancora chiesti da un'altra sezione
        local nuovi=()
        for p in "${mancanti[@]}"; do
            grep -qxF -- "$p" "$STATO_DIR/admin-pacchetti" 2>/dev/null || { nuovi+=("$p"); echo "$p" >> "$STATO_DIR/admin-pacchetti"; }
        done
        [ ${#nuovi[@]} -eq 0 ] || per_admin "sudo apt install -y ${nuovi[*]}"
        return 0
    fi
    apt_update
    passo "apt install ${mancanti[*]}"
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${mancanti[@]}"
}

# come installa_pacchetti, ma salta (con un avviso) quelli che questa versione non ha
installa_se_esistono() {
    local p da=()
    [ "$SUDO_OK" = 1 ] && apt_update
    for p in "$@"; do
        if installato "$p" || esiste_pacchetto "$p"; then da+=("$p"); else info "$p non c'e' su questa versione: salto."; fi
    done
    [ ${#da[@]} -eq 0 ] || installa_pacchetti "${da[@]}"
}

# ---------- repository apt ----------
# repo_ha_suite URI SUITE — il repository ha quella versione (per esempio noble)?
repo_ha_suite() {
    curl -fsSIL --max-time 20 "${1%/}/dists/$2/InRelease" >/dev/null 2>&1 \
        || curl -fsSIL --max-time 20 "${1%/}/dists/$2/Release" >/dev/null 2>&1
}

# prima_suite_disponibile URI SUITE... — stampa la prima che il repository ha
prima_suite_disponibile() {
    local uri="$1" s
    shift
    for s in "$@"; do
        [ -n "$s" ] && repo_ha_suite "$uri" "$s" && { echo "$s"; return 0; }
    done
    return 1
}

repo_configurato() {  # $1 URI: c'e' gia' in qualche file di apt?
    grep -rqsF -- "${1%/}" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null
}

# aggiungi_repo NOME URL_CHIAVE URI SUITE COMPONENTI [ARCH] [IMPRONTA]
# Chiave scaricata in https in /etc/apt/keyrings/NOME.gpg, riga "deb [signed-by=...]" in
# /etc/apt/sources.list.d/NOME.list. Se l'URI e' gia' in un altro file non tocca niente (due righe con
# chiavi diverse per lo stesso repository fermerebbero apt). Con IMPRONTA controlla la chiave.
aggiungi_repo() {
    local nome="$1" url_chiave="$2" uri="$3" suite="$4" comp="$5" arch="${6:-}" impronta="${7:-}"
    local keyring="$KEYRINGS/$nome.gpg" lista="/etc/apt/sources.list.d/$nome.list" riga tmp trovata
    case "$url_chiave" in https://*) ;; *) muori "Chiave di $nome non in https: $url_chiave" ;; esac
    riga="deb [${arch:+arch=$arch }signed-by=$keyring] $uri $suite${comp:+ $comp}"
    if [ -f "$lista" ] && [ -s "$keyring" ] && grep -qxF -- "$riga" "$lista"; then
        return 0
    fi
    if [ ! -f "$lista" ] && repo_configurato "$uri"; then
        info "Repository $uri gia' configurato (da un altro file): lo lascio com'e'."
        return 0
    fi
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo install -d -m 0755 $KEYRINGS && curl -fsSL $url_chiave | sudo gpg --dearmor --yes -o $keyring"
        per_admin "echo '$riga' | sudo tee $lista"
        return 0
    fi
    passo "Repository $nome ($uri $suite)"
    tmp="$(mktemp -d)"
    curl -fsSL --proto '=https' -o "$tmp/chiave" "$url_chiave"
    if grep -q -- '-----BEGIN PGP' "$tmp/chiave"; then
        gpg --dearmor < "$tmp/chiave" > "$tmp/chiave.gpg"
    else
        cp "$tmp/chiave" "$tmp/chiave.gpg"
    fi
    if [ -n "$impronta" ]; then
        trovata="$(gpg --show-keys --with-colons "$tmp/chiave.gpg" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')"
        if [ "$trovata" != "$impronta" ]; then
            rm -rf "$tmp"
            muori "La chiave di $nome non ha l'impronta attesa ($impronta): non la installo."
        fi
    fi
    sudo install -d -m 0755 "$KEYRINGS"
    sudo install -m 0644 "$tmp/chiave.gpg" "$keyring"
    rm -rf "$tmp"
    echo "$riga" | sudo tee "$lista" >/dev/null
    rm -f "$STATO_DIR/apt-aggiornato"
}

# ---------- Flathub ----------
assicura_flathub() {
    installa_pacchetti flatpak
    ha flatpak || return 1
    if flatpak remotes --columns=name 2>/dev/null | grep -x flathub >/dev/null; then
        return 0
    fi
    if [ "$SUDO_OK" = 1 ]; then
        sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    else
        flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    fi
}

# installa_flatpak ID "nome" — da Flathub, per tutto il PC (con sudo) o solo per l'utente
installa_flatpak() {
    if flatpak info "$1" >/dev/null 2>&1; then
        ok "$2 gia' installato (Flathub)"
        return 0
    fi
    assicura_flathub || { avviso "Flatpak non disponibile: $2 non installato."; return 0; }
    passo "$2 da Flathub ($1)"
    if [ "$SUDO_OK" = 1 ]; then
        sudo flatpak install -y --noninteractive flathub "$1"
    else
        flatpak install -y --noninteractive --user flathub "$1"
    fi
}

# ---------- file di avvio della shell ----------
# blocco_file FILE NOME CONTENUTO — tiene CONTENUTO tra i marcatori "# >>> NOME >>>" e
# "# <<< NOME <<<": lo aggiunge se manca, lo sostituisce se e' cambiato.
blocco_file() {
    local file="$1" nome="$2" contenuto="$3"
    mkdir -p "$(dirname "$file")"
    touch "$file"
    BLOCCO="# >>> $nome >>>
$contenuto
# <<< $nome <<<" python3 - "$file" "$nome" <<'PY'
import os, re, sys
path, nome = sys.argv[1], sys.argv[2]
blocco = os.environ["BLOCCO"]
s = open(path).read()
pat = re.compile(r"# >>> " + re.escape(nome) + r" >>>\n.*?# <<< " + re.escape(nome) + r" <<<", re.S)
if pat.search(s):
    nuovo = pat.sub(lambda _: blocco, s, count=1)
else:
    nuovo = (s.rstrip("\n") + "\n\n" if s.strip() else "") + blocco + "\n"
if nuovo != s:
    open(path, "w").write(nuovo)
PY
}

assicura_local_bin_nel_path() {
    mkdir -p "$HOME/.local/bin"
    # shellcheck disable=SC2016
    blocco_file "$HOME/.bashrc" "agents-linux-setup path" 'case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac'
}

# ---------- Node con nvm (nella home, senza sudo) ----------
# esegue "$@" senza -e e -u (nvm non li sopporta), poi li rimette com'erano
senza_rigore() {
    local prima="$-" rc
    set +eu
    "$@"
    rc=$?
    [[ "$prima" == *e* ]] && set -e
    [[ "$prima" == *u* ]] && set -u
    return "$rc"
}

carica_nvm() {
    export NVM_DIR="$HOME/.nvm"
    # shellcheck disable=SC1091
    [ -s "$NVM_DIR/nvm.sh" ] && senza_rigore . "$NVM_DIR/nvm.sh"
    ha nvm
}

node_major() { node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0; }

# Node LTS con nvm, come sui PC di prima: niente sudo, npm -g resta nella home (Codex, Copilot CLI).
assicura_node() {
    if ! carica_nvm; then
        ha git || muori "Serve git per installare nvm."
        passo "nvm $NVM_VERSIONE (installazione manuale documentata: git clone del tag)"
        git -c advice.detachedHead=false clone -q --depth 1 --branch "$NVM_VERSIONE" https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
        carica_nvm || muori "nvm non si carica."
    fi
    # shellcheck disable=SC2016
    blocco_file "$HOME/.bashrc" "nvm" 'export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"'
    senza_rigore nvm use --silent default >/dev/null 2>&1 || true
    if [ "$(node_major)" -lt 22 ] || ! [[ "$(command -v node)" == "$HOME/.nvm/"* ]]; then
        passo "Node LTS con nvm"
        senza_rigore nvm install --lts --no-progress >/dev/null || muori "nvm install --lts non riuscito."
        senza_rigore nvm alias default 'lts/*' >/dev/null
        senza_rigore nvm use --silent default >/dev/null
    fi
    ok "Node $(node -v) (nvm)"
}

# ---------- varie ----------
riavvio_richiesto() { [ -f /var/run/reboot-required ]; }

# copia un file solo se e' diverso; stampa "cambiato" se l'ha scritto
copia_se_diverso() {  # $1 sorgente, $2 destinazione, $3 permessi
    if [ -f "$2" ] && cmp -s "$1" "$2"; then return 0; fi
    mkdir -p "$(dirname "$2")"
    install -m "${3:-0644}" "$1" "$2"
    echo cambiato
}

# prepara: tutto quello che serve prima di una sezione (anche lanciata da sola)
prepara() {
    inizia_stato
    rileva_distro
    [ "$(id -u)" = 0 ] && muori "Non lanciarlo come root: lancialo con il tuo utente, chiede lui sudo quando serve."
    rileva_ruolo
    prepara_sudo
    export RUOLO
}

# per le sezioni lanciate da sole: ./sezioni/NN-nome.sh [--chiedi] [--predefinite] [--senza-sudo] [--ruolo pc|server]
esegui_da_sola() {  # $1 funzione, resto: argomenti
    local f="$1"
    shift
    set -euo pipefail
    leggi_opzioni_comuni "$@"
    [ ${#ARGOMENTI_RESTANTI[@]} -eq 0 ] || muori "Opzioni sconosciute: ${ARGOMENTI_RESTANTI[*]}"
    prepara
    "$f"
    [ -s "$STATO_DIR/riepilogo" ] && { echo; cat "$STATO_DIR/riepilogo"; }
    stampa_da_fare_e_admin
}
