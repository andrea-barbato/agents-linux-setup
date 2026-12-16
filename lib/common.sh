#!/bin/bash
# lib/common.sh — funzioni comuni di agents-pc-setup: lingua e messaggi, domande con le scelte
# salvate, sudo, pacchetti e repository apt, Flathub, Node (nvm), rilevamento di distribuzione, desktop
# e ruolo. Si carica con "." da setup.sh, login.sh, verify.sh, update.sh e dalle sezioni; non fa niente
# da solo.
#
# Lingua: i messaggi esistono in inglese e in italiano. Ogni funzione dei messaggi e delle domande
# prende prima il testo inglese e poi quello italiano (come il setup del bridge): ok "Done" "Fatto".
# Un testo solo vale per tutte e due (comandi, nomi). La lingua la chiede setup.sh al primo giro e
# resta in ~/.config/agents-pc-setup/scelte (lingua=en|it); --lang en|it la cambia. Gli strumenti
# installati in ~/.local/bin leggono la stessa scelta (o LINUX_SETUP_LANG dall'ambiente).
#
# Variabili che si possono cambiare dall'ambiente:
#   GITHUB_OWNER           account GitHub degli strumenti personali (predefinito andrea-barbato)
#   CODE_DIR               where to clone them (default: the folder that holds agents-pc-setup;
#                          ~/coding/<account> if it already exists)
#   PERSONAL_TOOLS         un altro elenco di strumenti personali ("repo1 repo2")
#   (i nomi di prima, GITHUB_PROPRIETARIO, CARTELLA_CODICE e STRUMENTI_PERSONALI_LISTA, valgono ancora)
#   LINUX_SETUP_LANG       en o it, al posto della scelta salvata
#   LINUX_SETUP_OS_RELEASE un altro file al posto di /etc/os-release (solo per le prove)

# Le variabili globali qui sotto le usano gli script che caricano questo file.
# shellcheck disable=SC2034
# caricato una volta sola
[ -n "${LINUX_SETUP_LIB:-}" ] && return 0
LINUX_SETUP_LIB=1

LINUX_SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NOME_PROGETTO=agents-pc-setup
# agents-linux-setup: the name until December 2026. A PC set up before has its config folder, its blocks
# in ~/.bashrc and ~/.xsessionrc and some files with that name: they are moved or recognised and
# replaced, never doubled.
NOME_VECCHIO=agents-linux-setup
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$NOME_PROGETTO"
CONFIG_VECCHIO="${XDG_CONFIG_HOME:-$HOME/.config}/$NOME_VECCHIO"
# the old folder moves to the new name; a link stays in its place, so after.sh, the private layer and the
# tools already copied in ~/.local/bin find it at either path
# (verify.sh is read only: SOLA_LETTURA=1, it reads the old folder where it is)
if [ -d "$CONFIG_VECCHIO" ] && [ ! -L "$CONFIG_VECCHIO" ] && [ ! -e "$CONFIG_DIR" ]; then
    if [ "${SOLA_LETTURA:-0}" = 1 ]; then
        CONFIG_DIR="$CONFIG_VECCHIO"
    else
        mv "$CONFIG_VECCHIO" "$CONFIG_DIR" && ln -s "$NOME_PROGETTO" "$CONFIG_VECCHIO"
    fi
fi
SCELTE="$CONFIG_DIR/scelte"
OS_RELEASE="${LINUX_SETUP_OS_RELEASE:-/etc/os-release}"
GITHUB_PROPRIETARIO="${GITHUB_OWNER:-${GITHUB_PROPRIETARIO:-andrea-barbato}}"
# Default: next to agents-pc-setup, wherever it was cloned. PCs set up before keep ~/coding/<account>
# if it is there.
CARTELLA_CODICE_PREDEFINITA="$(dirname "$LINUX_SETUP_DIR")"
[ -d "$HOME/coding/$GITHUB_PROPRIETARIO" ] && CARTELLA_CODICE_PREDEFINITA="$HOME/coding/$GITHUB_PROPRIETARIO"
CARTELLA_CODICE="${CODE_DIR:-${CARTELLA_CODICE:-$CARTELLA_CODICE_PREDEFINITA}}"
# gli strumenti per agenti della sezione agents (repository di GITHUB_OWNER); un altro elenco con
# PERSONAL_TOOLS="nome1 nome2", dall'ambiente
read -r -a STRUMENTI_PERSONALI <<< "${PERSONAL_TOOLS:-${STRUMENTI_PERSONALI_LISTA:-agents-telegram-discord-bridge agents-account-switcher agents-codex-autoresume agents-chat-port agents-chat-search}}"
KEYRINGS=/etc/apt/keyrings
NVM_VERSIONE=v0.40.3

# opzioni comuni (le imposta leggi_opzioni_comuni o lo script che carica questo file)
CHIEDI_DI_NUOVO="${CHIEDI_DI_NUOVO:-0}"
PREDEFINITE="${PREDEFINITE:-0}"
SENZA_SUDO="${SENZA_SUDO:-0}"
RUOLO="${RUOLO:-}"
PROFILO="${PROFILO:-}"
SUDO_OK=0

export PATH="$HOME/.local/bin:$PATH"
# USER manca in alcuni ambienti (cron, container, servizi): si ricava dall'utente vero
USER="${USER:-$(id -un 2>/dev/null || id -u)}"
export USER

# ---------- lingua ----------
# t "english" "italiano": il testo nella lingua scelta (con un testo solo, quello)
t() { if [ "${LINGUA:-en}" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
lingua_del_sistema() { case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) echo it ;; *) echo en ;; esac; }
lingua_salvata() { sed -n 's/^lingua=//p' "$SCELTE" 2>/dev/null | head -n 1 || true; }
imposta_lingua() {  # $1 en|it, $2 1 = salvala
    case "$1" in en|it) ;; *) echo "--lang: en | it" >&2; exit 2 ;; esac
    LINGUA="$1"
    export LINUX_SETUP_LANG="$LINGUA"
    [ "${2:-0}" = 1 ] && salva_scelta lingua "$LINGUA"
    return 0
}
# all'avvio: dall'ambiente, dalla scelta salvata, dalla lingua del sistema
LINGUA="${LINUX_SETUP_LANG:-}"
case "$LINGUA" in en|it) ;; *) LINGUA="$(lingua_salvata)" ;; esac
case "$LINGUA" in en|it) ;; *) LINGUA="$(lingua_del_sistema)" ;; esac
export LINUX_SETUP_LANG="$LINGUA"

# setup.sh, al primo giro (o con --ask): la domanda in tutte e due le lingue
scegli_lingua() {
    local def r
    if [ -n "$(lingua_salvata)" ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then return 0; fi
    def="$LINGUA"
    if [ "$PREDEFINITE" = 1 ] || [ ! -t 0 ]; then
        imposta_lingua "$def" 1
        return 0
    fi
    if [ "$def" = it ]; then
        read -r -p "🌐 Language / Lingua: [1] English  [2] Italiano  (Invio = 2) " r || r=""
    else
        read -r -p "🌐 Language / Lingua: [1] English  [2] Italiano  (Enter = 1) " r || r=""
    fi
    case "$r" in 1|en|EN|e*|E*) r=en ;; 2|it|IT|i*|I*) r=it ;; *) r="$def" ;; esac
    imposta_lingua "$r" 1
}

# ---------- messaggi ----------
ok()     { echo "✅ $(t "$@")"; }
info()   { echo "ℹ️  $(t "$@")"; }
avviso() { echo "⚠️ $(t "$@")"; }
errore() { echo "❌ $(t "$@")" >&2; }
muori()  { errore "$@"; exit 1; }
titolo() { echo; echo "━━━ $(t "$@") ━━━"; }
passo()  { echo "▶ $(t "$@")"; }
ha()     { command -v "$1" >/dev/null 2>&1; }
si_no()  { if [ "$1" = 1 ] || [ "$1" = si ] || [ "$1" = yes ]; then t yes si; else t no no; fi; }

# ---------- stato della corsa ----------
# File temporanei: le sezioni girano in una subshell e da li' aggiornano riepilogo, cose da fare e
# comandi per l'admin.
inizia_stato() {
    [ -n "${STATO_DIR:-}" ] && [ -d "$STATO_DIR" ] && return 0
    STATO_DIR="$(mktemp -d "${TMPDIR:-/tmp}/$NOME_PROGETTO.XXXXXX")"
    export STATO_DIR
    trap 'fine_corsa' EXIT
}

fine_corsa() {
    [ -n "${SUDO_VIVO_PID:-}" ] && kill "$SUDO_VIVO_PID" 2>/dev/null
    [ -n "${STATO_DIR:-}" ] && rm -rf "$STATO_DIR"
    return 0
}

# una riga per il riepilogo finale
annota()   { { t "$@"; echo; } >> "$STATO_DIR/riepilogo"; }
# una cosa che resta da fare a mano (riavvio, accesso da rifare, ...)
da_fare()  {
    local s
    s="$(t "$@")"
    grep -qxF -- "$s" "$STATO_DIR/da-fare" 2>/dev/null || echo "$s" >> "$STATO_DIR/da-fare"
}
# un comando che deve lanciare l'admin (PC senza sudo): un testo solo, e' un comando
per_admin() { grep -qxF -- "$*" "$STATO_DIR/admin" 2>/dev/null || echo "$*" >> "$STATO_DIR/admin"; }

stampa_da_fare_e_admin() {
    if [ -s "$STATO_DIR/da-fare" ]; then
        echo
        echo "📌 $(t "To do by hand:" "Da fare a mano:")"
        sed 's/^/   - /' "$STATO_DIR/da-fare"
    fi
    if [ -s "$STATO_DIR/admin" ]; then
        echo
        echo "🧑‍🔧 $(t "No sudo here. Commands to send to whoever administers this PC (then run the setup again):" \
                  "Qui non c'e' sudo. Comandi da mandare a chi amministra il PC (poi rilancia il setup):")"
        echo "------------------------------------------------"
        cat "$STATO_DIR/admin"
        echo "------------------------------------------------"
    fi
}

# ---------- opzioni comuni ----------
# Legge --ask, --defaults, --no-sudo, --role e --lang; il resto finisce in ARGOMENTI_RESTANTI.
leggi_opzioni_comuni() {
    ARGOMENTI_RESTANTI=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --ask) CHIEDI_DI_NUOVO=1 ;;
            --defaults) PREDEFINITE=1 ;;
            --no-sudo) SENZA_SUDO=1 ;;
            --role) RUOLO="${2:-}"; shift
                    case "$RUOLO" in pc|server) ;; *) muori "--role: pc | server" ;; esac ;;
            --lang) imposta_lingua "${2:-}" 1; shift ;;
            --profile) PROFILO="${2:-}"; shift
                       case "$PROFILO" in remoto|postazione|entrambi) ;; *) muori "--profile: remoto | postazione | entrambi" ;; esac ;;
            *) ARGOMENTI_RESTANTI+=("$1") ;;
        esac
        shift
    done
}

# ---------- scelte salvate ----------
# ~/.config/agents-pc-setup/scelte: una riga chiave=valore per ogni risposta data. Con --ask si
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

dimentica_scelta() {  # $1 key: the next run asks it again
    local tmp
    [ -f "$SCELTE" ] || return 0
    tmp="$(mktemp "$CONFIG_DIR/.scelte.XXXXXX")"
    grep -v "^$1=" "$SCELTE" > "$tmp" || true
    mv "$tmp" "$SCELTE"
}

# The setup never uninstalls: a "si" turned into "no" only stops installing it. Where to find the command.
ricorda_come_togliere() {  # $1 what (already in the chosen language)
    info "Not uninstalling $1: the setup never removes anything. To remove it: docs/STRUMENTI.en.md, \"Removing something\"." \
         "Non disinstallo $1: il setup non toglie mai niente. Per toglierlo: docs/STRUMENTI.md, \"Togliere qualcosa\"."
}

# Le sezioni avevano nomi italiani: le scelte salvate con quei nomi passano ai nomi nuovi (una volta).
migra_scelte() {
    [ -f "$SCELTE" ] && grep -q '^sezione\.' "$SCELTE" 2>/dev/null || return 0
    sed -i -E 's/^sezione\.terminale=/section.terminal=/; s/^sezione\.protezioni=/section.protections=/;
        s/^sezione\.accesso-remoto=/section.remote-access=/; s/^sezione\.agenti=/section.agents=/;
        s/^sezione\.programmi=/section.programs=/; s/^sezione\.desktop-remoto=/section.remote-desktop=/;
        s/^sezione\.([a-z-]+)=/section.\1=/' "$SCELTE"
}
migra_scelte

interattivo() { [ "$PREDEFINITE" != 1 ] && [ -t 0 ]; }

# risposta "si'" in tutte e due le lingue (y, yes, s, si)
risposta_si() { case "$1" in [sSyY]*) return 0 ;; *) return 1 ;; esac; }
suggerimento_sn() {  # $1 S|N → [Y/n] o [S/n] ...
    if [ "$1" = S ]; then t "[Y/n]" "[S/n]"; else t "[y/N]" "[s/N]"; fi
}

# chiedi_sn CHIAVE "question" "domanda" S|N — 0 se la risposta e' si'. La risposta viene salvata.
chiedi_sn() {
    local chiave="$1" domanda def="${4:-S}" salvata risposta
    domanda="$(t "$2" "$3")"
    salvata="$(scelta "$chiave")"
    if [ -n "$salvata" ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then
        echo "   $domanda → $(si_no "$salvata") ($(t "saved choice" "scelta salvata"))"
        [ "$salvata" = si ]
        return
    fi
    case "$salvata" in si) def=S ;; no) def=N ;; esac
    if ! interattivo; then
        # con --defaults la predefinita diventa la scelta (verify.sh la ritrova); senza terminale no
        if [ "$PREDEFINITE" = 1 ]; then
            if [ "$def" = S ]; then salva_scelta "$chiave" si; else salva_scelta "$chiave" no; fi
        fi
        [ "$def" = S ]
        return
    fi
    read -r -p "❓ $domanda $(suggerimento_sn "$def") " risposta || risposta=""
    if [ -z "$risposta" ]; then
        [ "$def" = S ] && risposta=si || risposta=no
    elif risposta_si "$risposta"; then
        risposta=si
    else
        risposta=no
    fi
    # the new answer replaces the old one; from "si" to "no" nothing is uninstalled
    [ "$salvata" = si ] && [ "$risposta" = no ] && ricorda_come_togliere "($chiave)"
    salva_scelta "$chiave" "$risposta"
    [ "$risposta" = si ]
}

# chiedi_tra CHIAVE "question" "domanda" PREDEFINITA opzione1 opzione2 ... — la scelta va in RISPOSTA.
chiedi_tra() {
    local chiave="$1" domanda def="$4" salvata r i o
    domanda="$(t "$2" "$3")"
    shift 4
    salvata="$(scelta "$chiave")"
    if [ -n "$salvata" ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then
        echo "   $domanda → $salvata ($(t "saved choice" "scelta salvata"))"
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
            if [ "$o" = "$def" ]; then echo "   $i) $o  ($(t default predefinita))"; else echo "   $i) $o"; fi
            i=$((i + 1))
        done
        read -r -p "   $(t "Number or name [Enter = $def]: " "Numero o nome [Invio = $def]: ")" r || r=""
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
        avviso "Not a valid answer: $r" "Risposta non valida: $r"
    done
}

# scelta_o KEY OLD_KEY — the saved choice of KEY, or else that of OLD_KEY (the group it came from
# before the groups were split). Read only: verify.sh uses it too.
scelta_o() {
    local v
    v="$(scelta "$1")"
    [ -n "$v" ] || v="$(scelta "$2")"
    echo "$v"
}

# A "light" PC: 8 GB of RAM or less, or the system on a spinning disk. There the heavy programs
# (Edge, VS Code, the Flathub apps) start unticked.
pc_leggero() {
    local kb src
    kb="$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null)"
    [ "${kb:-0}" -le $((8 * 1024 * 1024)) ] && return 0
    src="$(findmnt -no SOURCE / 2>/dev/null | sed 's/\[.*//')"
    [ -b "$src" ] && lsblk -nso TYPE,ROTA "$src" 2>/dev/null | awk '$1 == "disk" && $2 == 1 {f = 1} END {exit !f}'
}

# predef_voce OLD_KEY INSTALLED HEAVY DEFAULT — default answer (S|N) for one item of a list:
# ticked if already installed; else what was answered for the old group (OLD_KEY, - if none);
# else unticked if HEAVY=1 on a light PC; else DEFAULT.
predef_voce() {
    local old=""
    [ "$2" = 1 ] && { echo S; return; }
    [ "$1" != - ] && old="$(scelta "$1")"
    case "$old" in si) echo S; return ;; no) echo N; return ;; esac
    if [ "$3" = 1 ] && pc_leggero; then echo N; else echo "$4"; fi
}

# chiedi_lista KEY "title" "titolo" "item|label|etichetta|S|N" ... — a list to tick (whiptail; without it,
# one yes/no question per item). Every item is saved as KEY.item=si|no; the ticked ones go in LISTA_SI.
# Once every item is saved it is not asked again (only with --ask).
LISTA_SI=()
chiedi_lista() {
    local chiave="$1" titolo spec item en it def manca=0 r out
    local -a voci=() predef=() etichette=() args=()
    titolo="$(t "$2" "$3")"
    shift 3
    LISTA_SI=()
    for spec in "$@"; do
        IFS='|' read -r item en it def <<< "$spec"
        voci+=("$item"); etichette+=("$(t "$en" "$it")")
        r="$(scelta "$chiave.$item")"
        case "$r" in si) def=S ;; no) def=N ;; *) manca=1 ;; esac
        predef+=("$def")
    done
    if [ "$manca" = 0 ] && [ "$CHIEDI_DI_NUOVO" != 1 ]; then
        for r in "${!voci[@]}"; do [ "${predef[$r]}" = S ] && LISTA_SI+=("${voci[$r]}"); done
        echo "   $titolo → ${LISTA_SI[*]:-$(t none nessuno)} ($(t "saved choice" "scelta salvata"))"
        return 0
    fi
    if ! interattivo; then
        for r in "${!voci[@]}"; do
            [ "${predef[$r]}" = S ] && LISTA_SI+=("${voci[$r]}")
            [ "$PREDEFINITE" = 1 ] && salva_scelta "$chiave.${voci[$r]}" "$(if [ "${predef[$r]}" = S ]; then echo si; else echo no; fi)"
        done
        return 0
    fi
    if ha whiptail && [ -t 2 ]; then
        for r in "${!voci[@]}"; do
            args+=("${voci[$r]}" "${etichette[$r]}" "$(if [ "${predef[$r]}" = S ]; then echo ON; else echo OFF; fi)")
        done
        # whiptail draws on stdout and answers on stderr: swapped, the answer is what we read.
        # Cancel or Esc = nothing ticked.
        out="$(whiptail --title "$NOME_PROGETTO" --separate-output --checklist \
            "$titolo"$'\n'"$(t "Space: tick/untick. Enter: confirm." "Spazio: spunta/togli. Invio: conferma.")" \
            $((${#voci[@]} + 9)) 76 "${#voci[@]}" "${args[@]}" 3>&1 1>&2 2>&3)" || out=""
        for r in "${!voci[@]}"; do
            if grep -qxF -- "${voci[$r]}" <<< "$out"; then
                LISTA_SI+=("${voci[$r]}"); salva_scelta "$chiave.${voci[$r]}" si
            else
                [ "$(scelta "$chiave.${voci[$r]}")" = si ] && ricorda_come_togliere "${etichette[$r]}"
                salva_scelta "$chiave.${voci[$r]}" no
            fi
        done
        echo "   $titolo → ${LISTA_SI[*]:-$(t none nessuno)}"
        return 0
    fi
    echo "❓ $titolo"
    for r in "${!voci[@]}"; do
        read -r -p "   ${etichette[$r]}? $(suggerimento_sn "${predef[$r]}") " out || out=""
        if { [ -z "$out" ] && [ "${predef[$r]}" = S ]; } || { [ -n "$out" ] && risposta_si "$out"; }; then
            LISTA_SI+=("${voci[$r]}"); salva_scelta "$chiave.${voci[$r]}" si
        else
            [ "$(scelta "$chiave.${voci[$r]}")" = si ] && ricorda_come_togliere "${etichette[$r]}"
            salva_scelta "$chiave.${voci[$r]}" no
        fi
    done
}
# presente01 NAME — 1 if NAME is a command or an installed package, else 0 (default of a list item)
presente01() { if ha "$1" || installato "$1"; then echo 1; else echo 0; fi; }

# Before the split: programmi.microsoft held Azure CLI, func, kubectl, Edge and pgAdmin, and
# programmi.sviluppo also psql. Their answers carry over once to the new groups (programmi.cloud,
# programmi.database, browser.edge), so a PC set up before is not asked those again.
migra_scelte_programmi() {
    local ms sv
    ms="$(scelta programmi.microsoft)"
    sv="$(scelta programmi.sviluppo)"
    if [ -n "$ms" ] && [ -z "$(scelta programmi.cloud)" ]; then salva_scelta programmi.cloud "$ms"; fi
    if [ -z "$(scelta programmi.database)" ]; then
        if [ "$sv" = si ] || [ "$ms" = si ]; then
            salva_scelta programmi.database si
        elif [ "$sv" = no ] && [ "$ms" = no ]; then
            salva_scelta programmi.database no
        fi
    fi
    if [ -z "$(scelta browser.edge)" ]; then
        if [ "$ms" = no ]; then
            salva_scelta browser.edge no
        elif [ "$ms" = si ] && installato microsoft-edge-stable; then
            salva_scelta browser.edge si
        fi
    fi
    return 0
}

# in_lista ITEM — was ITEM ticked in the last chiedi_lista?
in_lista() { [[ " ${LISTA_SI[*]} " == *" $1 "* ]]; }

# domanda di un momento, non salvata: conferma "question" "domanda" S|N
conferma() {
    local r def="${3:-S}"
    interattivo || { [ "$def" = S ]; return; }
    read -r -p "❓ $(t "$1" "$2") $(suggerimento_sn "$def") " r || r=""
    [ -z "$r" ] && { [ "$def" = S ]; return; }
    risposta_si "$r"
}

# ---------- distribuzione ----------
# Base Ubuntu dai campi di /etc/os-release: UBUNTU_CODENAME c'e' su Ubuntu e derivate (Xubuntu, Mint,
# Pop!_OS, ...). Imposta DISTRO_ID, DISTRO_NOME, BASE_CODENAME, BASE_VERSIONE, BASE_LTS, ARCH.
rileva_distro() {
    local d_id d_like d_ver d_ucn d_vcn d_nome
    # una volta sola (setup.sh la chiama gia' in "Prima di iniziare")
    [ -n "${DISTRO_RILEVATA:-}" ] && return 0
    DISTRO_RILEVATA=1
    [ -r "$OS_RELEASE" ] || muori "Cannot find $OS_RELEASE: unknown distribution." "Non trovo $OS_RELEASE: distribuzione sconosciuta."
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
        muori "$d_nome: Debian and the derivatives not based on Ubuntu (for example LMDE) are not supported yet. You need Ubuntu 22.04, 24.04, 26.04 or a derivative (Xubuntu, Linux Mint 21/22, ...)." \
              "$d_nome: Debian e le derivate che non partono da Ubuntu (per esempio LMDE) non sono ancora supportate. Servono Ubuntu 22.04, 24.04, 26.04 o una derivata (Xubuntu, Linux Mint 21/22, ...)."
    else
        muori "$d_nome is not supported: you need Ubuntu 22.04, 24.04, 26.04 or a derivative." \
              "$d_nome non e' supportata: servono Ubuntu 22.04, 24.04, 26.04 o una derivata."
    fi
    BASE_LTS=1
    case "$BASE_CODENAME" in
        jammy) BASE_VERSIONE=22.04 ;;
        noble) BASE_VERSIONE=24.04 ;;
        resolute) BASE_VERSIONE=26.04 ;;
        *) BASE_LTS=0
           if [ "$d_id" = ubuntu ]; then BASE_VERSIONE="$d_ver"; else BASE_VERSIONE="?"; fi
           avviso "$d_nome (base $BASE_CODENAME): the scripts are meant for the LTS releases 22.04, 24.04 and 26.04. Trying anyway." \
                  "$d_nome (base $BASE_CODENAME): gli script sono pensati per le LTS 22.04, 24.04 e 26.04. Provo lo stesso." ;;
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
    echo "${d[*]:-$(t none nessuno)}"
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
        info "Role: pc = laptop or desktop PC with a screen, used in front of it; server = no screen, reached remotely." \
             "Ruolo: pc = portatile o fisso con il desktop, usato davanti; server = senza schermo, raggiunto da remoto."
    fi
    chiedi_tra ruolo "What role does this PC have? (graphical boot: $(grafica_predefinita && echo yes || echo no))" \
        "Che ruolo ha questo PC? (avvio grafico: $(grafica_predefinita && echo si || echo no))" "$def" pc server
    RUOLO="$RISPOSTA"
}

# ---------- profilo ----------
# remoto: the PC works and the other PCs reach it (tmux at boot, ssh, a way in, agents, memory protections).
# postazione: from this PC you open the other PCs (network clients, ssh key, remote-pcs).
# entrambi: both. What is outside the profile is an extra: asked with the answer "no" (saved answers win).
rileva_profilo() {
    local def=entrambi vecchio
    vecchio="$(scelta profilo)"
    if [ -n "$PROFILO" ]; then
        salva_scelta profilo "$PROFILO"
        cambio_profilo "$vecchio"
        return 0
    fi
    [ "$RUOLO" = server ] && def=remoto
    if [ -z "$(scelta profilo)" ] || [ "$CHIEDI_DI_NUOVO" = 1 ]; then
        info "Profile: remoto = this PC works and the other PCs reach it (agents, tmux, ssh, bridge);" \
             "Profilo: remoto = questo PC lavora e lo raggiungi dagli altri (agent, tmux, ssh, bridge);"
        info "postazione = from this PC you open the other PCs; entrambi = both. The rest is extra (default no)." \
             "postazione = da questo PC apri gli altri; entrambi = tutte e due. Il resto e' extra (predefinito no)."
    fi
    chiedi_tra profilo "Profile of this PC?" "Profilo di questo PC?" "$def" remoto postazione entrambi
    PROFILO="$RISPOSTA"
    cambio_profilo "$vecchio"
}

# A new profile: the answers that came from the old profile's defaults are asked again with the new ones
# (section protections, tmux session at boot, Codex, agy, personal tools). The new answers replace the old ones; leaving
# the remoto part uninstalls nothing (ricorda_come_togliere).
cambio_profilo() {  # $1 the profile before (empty: first time)
    local vecchio="$1" k nuovo_def riaperte=""
    [ -n "$vecchio" ] && [ "$vecchio" != "$PROFILO" ] || return 0
    if profilo_remoto; then nuovo_def=si; else nuovo_def=no; fi
    # the answers whose default depends on the profile (agents: Claude Code is proposed in every profile)
    for k in section.protections terminale.autostart agenti.codex agenti.agy agenti.personali; do
        if [ -n "$(scelta "$k")" ] && [ "$(scelta "$k")" != "$nuovo_def" ]; then
            dimentica_scelta "$k"
            riaperte="$riaperte $k"
        fi
    done
    info "Profile changed: $vecchio → $PROFILO.${riaperte:+ Asking again, with the defaults of $PROFILO:$riaperte}" \
         "Profilo cambiato: $vecchio → $PROFILO.${riaperte:+ Richiedo, con le proposte di $PROFILO:$riaperte}"
    if [ "$nuovo_def" = no ] && [ -n "$riaperte" ]; then
        ricorda_come_togliere "$(t "what only the remoto profile needed" "quello che serviva solo al profilo remoto")"
    fi
}
profilo_remoto()     { [ "$PROFILO" = remoto ] || [ "$PROFILO" = entrambi ]; }
profilo_postazione() { [ "$PROFILO" = postazione ] || [ "$PROFILO" = entrambi ]; }

# ---------- sudo ----------
# SUDO_OK=1 se si puo' usare sudo. Senza sudo le sezioni fanno solo la parte nella home e scrivono i
# comandi per l'admin.
prepara_sudo() {
    SUDO_OK=0
    if [ "$SENZA_SUDO" = 1 ]; then
        info "No-sudo mode (--no-sudo): only the part in your home folder, the rest is for the admin." \
             "Modalita' senza sudo (--no-sudo): solo la parte nella home, il resto lo fa l'admin."
        return 0
    fi
    if sudo -n true 2>/dev/null; then
        SUDO_OK=1
    elif id -nG 2>/dev/null | grep -wE 'sudo|admin|wheel' >/dev/null; then
        if [ -t 0 ]; then
            info "The sudo password is needed (once: it then stays valid while the script works)." \
                 "Serve la password di sudo (una volta: poi resta valida finche' lo script lavora)."
            sudo -v && SUDO_OK=1
        else
            avviso "No terminal for the sudo password: going on without sudo." \
                   "Nessun terminale per la password di sudo: proseguo senza sudo."
        fi
    else
        info "$USER is not an administrator: only the part in your home folder, the rest is for the admin." \
             "$USER non e' tra gli amministratori: solo la parte nella home, il resto lo fa l'admin."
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
        avviso "Missing ${mancanti[*]}: the admin installs them (command in the summary)." \
               "Mancano ${mancanti[*]}: li installa l'admin (comando nel riepilogo)."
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
        if installato "$p" || esiste_pacchetto "$p"; then da+=("$p"); else info "$p is not available on this release: skipping." "$p non c'e' su questa versione: salto."; fi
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
    case "$url_chiave" in https://*) ;; *) muori "Key of $nome not over https: $url_chiave" "Chiave di $nome non in https: $url_chiave" ;; esac
    riga="deb [${arch:+arch=$arch }signed-by=$keyring] $uri $suite${comp:+ $comp}"
    if [ -f "$lista" ] && [ -s "$keyring" ] && grep -qxF -- "$riga" "$lista"; then
        return 0
    fi
    if [ ! -f "$lista" ] && repo_configurato "$uri"; then
        info "Repository $uri already configured (by another file): leaving it as it is." \
             "Repository $uri gia' configurato (da un altro file): lo lascio com'e'."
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
            muori "The key of $nome does not have the expected fingerprint ($impronta): not installing it." \
                  "La chiave di $nome non ha l'impronta attesa ($impronta): non la installo."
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
        ok "$2 already installed (Flathub)" "$2 gia' installato (Flathub)"
        return 0
    fi
    assicura_flathub || { avviso "Flatpak not available: $2 not installed." "Flatpak non disponibile: $2 non installato."; return 0; }
    passo "$2 $(t from da) Flathub ($1)"
    if [ "$SUDO_OK" = 1 ]; then
        sudo flatpak install -y --noninteractive flathub "$1"
    else
        flatpak install -y --noninteractive --user flathub "$1"
    fi
}

# ---------- Firefox dal repository di Mozilla ----------
# usato dalla sezione browser e da quella base, che passa Firefox al deb di Mozilla prima di togliere snap
# impronta della chiave di packages.mozilla.org, dalle istruzioni di Mozilla
MOZILLA_IMPRONTA=35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3

firefox_snap() { ha snap && snap list firefox >/dev/null 2>&1; }
firefox_da_mozilla() { LC_ALL=C apt-cache policy firefox 2>/dev/null | grep -A1 '^\s*\*\*\*' | grep packages.mozilla.org >/dev/null; }
firefox_deb_vero() { installato firefox && ! LC_ALL=C dpkg-query -W -f='${Version}' firefox 2>/dev/null | grep snap >/dev/null; }

firefox_mozilla() {
    local pin=/etc/apt/preferences.d/mozilla v
    aggiungi_repo mozilla https://packages.mozilla.org/apt/repo-signing-key.gpg \
        https://packages.mozilla.org/apt mozilla main "" "$MOZILLA_IMPRONTA"
    if [ "$SUDO_OK" != 1 ]; then
        return 0
    fi
    # il firefox di Mozilla vince sul pacchetto di Ubuntu che installa lo snap
    printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > "$STATO_DIR/pin"
    if ! cmp -s "$STATO_DIR/pin" "$pin"; then
        sudo install -m 0644 "$STATO_DIR/pin" "$pin"
    fi
    if firefox_snap; then
        # il profilo dello snap passa al deb (segnalibri, password, estensioni)
        if [ -d "$HOME/snap/firefox/common/.mozilla/firefox" ] && [ ! -d "$HOME/.mozilla/firefox" ]; then
            mkdir -p "$HOME/.mozilla"
            cp -a "$HOME/snap/firefox/common/.mozilla/firefox" "$HOME/.mozilla/"
            ok "Firefox profile copied from the snap to ~/.mozilla/firefox (the original stays in ~/snap/firefox)" \
               "Profilo di Firefox copiato dallo snap in ~/.mozilla/firefox (l'originale resta in ~/snap/firefox)"
        fi
        pkill -x firefox 2>/dev/null || true
        passo "Removing the Firefox snap" "Tolgo lo snap di Firefox"
        sudo snap remove firefox
    fi
    apt_update
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --allow-downgrades firefox
    case "${LANG:-}" in it_*) installa_se_esistono firefox-l10n-it ;; esac
    v="$(firefox --version 2>/dev/null)" || true
    ok "Firefox from the Mozilla repository: $v" "Firefox dal repository di Mozilla: $v"
}

# ---------- file di avvio della shell ----------
# blocco_file FILE NOME CONTENUTO — tiene CONTENUTO tra i marcatori "# >>> NOME >>>" e
# "# <<< NOME <<<": lo aggiunge se manca, lo sostituisce se e' cambiato.
blocco_file() {
    local file="$1" nome="$2" contenuto="$3"
    mkdir -p "$(dirname "$file")"
    touch "$file"
    # a block written with the old name of the project is replaced by the new one, not doubled
    BLOCCO="# >>> $nome >>>
$contenuto
# <<< $nome <<<" python3 - "$file" "$nome" "${nome//$NOME_PROGETTO/$NOME_VECCHIO}" <<'PY'
import os, re, sys
path, nome, vecchio = sys.argv[1], sys.argv[2], sys.argv[3]
blocco = os.environ["BLOCCO"]
s = open(path).read()
pat = re.compile(r"# >>> " + re.escape(nome) + r" >>>\n.*?# <<< " + re.escape(nome) + r" <<<", re.S)
pat_vecchio = re.compile(r"# >>> " + re.escape(vecchio) + r" >>>\n.*?# <<< " + re.escape(vecchio) + r" <<<", re.S)
if pat.search(s):
    nuovo = pat.sub(lambda _: blocco, s, count=1)
elif vecchio != nome and pat_vecchio.search(s):
    nuovo = pat_vecchio.sub(lambda _: blocco, s, count=1)
else:
    nuovo = (s.rstrip("\n") + "\n\n" if s.strip() else "") + blocco + "\n"
if nuovo != s:
    open(path, "w").write(nuovo)
PY
}

assicura_local_bin_nel_path() {
    mkdir -p "$HOME/.local/bin"
    # shellcheck disable=SC2016
    blocco_file "$HOME/.bashrc" "$NOME_PROGETTO path" 'case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac'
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
        ha git || muori "git is needed to install nvm." "Serve git per installare nvm."
        passo "nvm $NVM_VERSIONE ($(t "documented manual install: git clone of the tag" "installazione manuale documentata: git clone del tag"))"
        git -c advice.detachedHead=false clone -q --depth 1 --branch "$NVM_VERSIONE" https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
        carica_nvm || muori "nvm does not load." "nvm non si carica."
    fi
    # shellcheck disable=SC2016
    blocco_file "$HOME/.bashrc" "nvm" 'export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"'
    senza_rigore nvm use --silent default >/dev/null 2>&1 || true
    if [ "$(node_major)" -lt 22 ] || ! [[ "$(command -v node)" == "$HOME/.nvm/"* ]]; then
        passo "Node LTS $(t with con) nvm"
        senza_rigore nvm install --lts --no-progress >/dev/null || muori "nvm install --lts failed." "nvm install --lts non riuscito."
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
    [ "$(id -u)" = 0 ] && muori "Do not run it as root: run it as your own user, it asks for sudo when needed." \
                               "Non lanciarlo come root: lancialo con il tuo utente, chiede lui sudo quando serve."
    rileva_ruolo
    rileva_profilo
    prepara_sudo
    export RUOLO PROFILO
}

# per le sezioni lanciate da sole: ./sections/NN-nome.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]
esegui_da_sola() {  # $1 funzione, resto: argomenti
    local f="$1"
    shift
    set -euo pipefail
    leggi_opzioni_comuni "$@"
    [ ${#ARGOMENTI_RESTANTI[@]} -eq 0 ] || muori "Unknown options: ${ARGOMENTI_RESTANTI[*]}" "Opzioni sconosciute: ${ARGOMENTI_RESTANTI[*]}"
    prepara
    "$f"
    [ -s "$STATO_DIR/riepilogo" ] && { echo; cat "$STATO_DIR/riepilogo"; }
    stampa_da_fare_e_admin
}
