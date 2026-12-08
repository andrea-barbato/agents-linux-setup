#!/bin/bash
# setup.sh — prepara un PC Ubuntu (22.04, 24.04, 26.04) o una derivata (Xubuntu, Linux Mint, ...):
# programmi, protezioni, tmux, accesso remoto con Twingate e agent da terminale.
#
# Due ruoli: pc (portatile o fisso con il desktop XFCE) e server (senza schermo, raggiunto con
# Twingate; anche SENZA sudo: allora fa solo la parte nella home e stampa i comandi per l'admin).
# Ogni sezione prima chiede se farla; le risposte restano in ~/.config/agents-linux-setup/scelte, cosi' un
# secondo giro non richiede niente. Rilanciabile: quello che e' gia' a posto non viene toccato.
# Alla fine: riepilogo, accessi guidati (login.sh) e, se c'e', ~/.config/agents-linux-setup/dopo.sh.
#
# Uso:  ./setup.sh                    tutte le sezioni del ruolo
#       ./setup.sh --sezione NOME     solo quella sezione (si puo' ripetere)
#       ./setup.sh --chiedi           richiede anche le scelte gia' salvate
#       ./setup.sh --predefinite      nessuna domanda: scelte salvate o, se mancano, le predefinite
#       ./setup.sh --ruolo pc|server  ruolo senza domanda
#       ./setup.sh --senza-sudo       solo la parte nella home, anche se sudo c'e'
#       ./setup.sh --elenco           sezioni e scelte salvate, poi esce
#       ./setup.sh --help
set -euo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/comune.sh
. "$QUI/lib/comune.sh"
for f in "$QUI"/sezioni/[0-9][0-9]-*.sh; do
    # shellcheck disable=SC1090
    . "$f"
done

# nome|ruoli|domanda predefinita sul pc|sul server|descrizione
SEZIONI=(
    "base|pc server|S|S|aggiornamenti, strumenti di base, GitHub CLI, kernel HWE"
    "desktop|pc|S|-|XFCE in stile Ubuntu: pannello, tema, ~/.xsessionrc"
    "browser|pc|S|-|Google Chrome e Firefox"
    "terminale|pc server|S|S|tmux: mouse, appunti, sessione all'accensione, ripristino"
    "protezioni|pc server|S|S|memoria esaurita (zram, earlyoom), difese per gli agent, NVIDIA"
    "accesso-remoto|pc server|N|S|ssh con le chiavi, Twingate, niente sospensione, riavvio dopo un crash"
    "agenti|pc server|S|S|Claude Code, Codex, agy, Copilot CLI e gli strumenti personali"
    "programmi|pc server|S|S|sviluppo, lavoro Microsoft, ufficio, Discord, client API"
    "desktop-remoto|server|-|N|desktop leggero via VNC, spento finche' non serve"
)

uso() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }

campo() {  # $1 riga di SEZIONI, $2 numero del campo
    echo "$1" | cut -d'|' -f"$2"
}

riga_sezione() {
    local r
    for r in "${SEZIONI[@]}"; do
        [ "$(campo "$r" 1)" = "$1" ] && { echo "$r"; return 0; }
    done
    return 1
}

elenco() {
    local r
    echo "Sezioni (nome — ruoli — cosa fa):"
    for r in "${SEZIONI[@]}"; do
        printf '  %-15s %-10s %s\n' "$(campo "$r" 1)" "$(campo "$r" 2)" "$(campo "$r" 5)"
    done
    echo
    if [ -s "$SCELTE" ]; then
        echo "Scelte salvate ($SCELTE):"
        sed 's/^/  /' "$SCELTE"
    else
        echo "Nessuna scelta salvata ancora ($SCELTE)."
    fi
}

ESITI=()

# esegui_sezione NOME FORZATA(0|1)
esegui_sezione() {
    local nome="$1" forzata="$2" r def descr rc
    r="$(riga_sezione "$nome")" || muori "Sezione sconosciuta: $nome (./setup.sh --elenco)"
    descr="$(campo "$r" 5)"
    # le sezioni di un altro ruolo si saltano in silenzio, se non sono chieste per nome
    [[ " $(campo "$r" 2) " == *" $RUOLO "* ]] || [ "$forzata" = 1 ] || return 0
    titolo "Sezione $nome — $descr"
    if [[ " $(campo "$r" 2) " != *" $RUOLO "* ]]; then
        avviso "La sezione $nome e' pensata per il ruolo $(campo "$r" 2), questo PC e' $RUOLO: la faccio lo stesso."
    fi
    if [ "$forzata" != 1 ]; then
        if [ "$RUOLO" = pc ]; then def="$(campo "$r" 3)"; else def="$(campo "$r" 4)"; fi
        if ! chiedi_sn "sezione.$nome" "Fare la sezione $nome?" "$def"; then
            ESITI+=("⏭️  $nome: saltata")
            return 0
        fi
    fi
    # in una subshell: un errore ferma la sezione, non tutto lo setup
    set +e
    ( set -e; "sezione_${nome//-/_}" )
    rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        ESITI+=("✅ $nome")
    else
        ESITI+=("❌ $nome: interrotta da un errore (codice $rc): rilancia ./setup.sh --sezione $nome")
    fi
}

# il file dopo.sh dello strato privato: solo se e' tuo e nessun altro puo' scriverlo
esegui_dopo() {
    local dopo="$CONFIG_DIR/dopo.sh"
    [ -f "$dopo" ] || return 0
    titolo "Passi del livello privato ($dopo)"
    if [ "$(stat -c %u "$dopo")" != "$(id -u)" ] || [ -n "$(find "$dopo" -perm /022 2>/dev/null)" ]; then
        avviso "$dopo non e' tuo o altri possono modificarlo: non lo eseguo (chmod 700 $dopo)."
        return 0
    fi
    set +e
    LINUX_SETUP_DIR="$QUI" LINUX_SETUP_RUOLO="$RUOLO" LINUX_SETUP_SUDO="$SUDO_OK" \
        LINUX_SETUP_BASE="$BASE_CODENAME" bash "$dopo"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        ok "dopo.sh completato"
    else
        avviso "dopo.sh e' finito con il codice $rc"
    fi
}

# ---------- argomenti ----------
SOLO=()
MOSTRA_ELENCO=0
leggi_opzioni_comuni "$@"
set -- ${ARGOMENTI_RESTANTI[@]+"${ARGOMENTI_RESTANTI[@]}"}
while [ $# -gt 0 ]; do
    case "$1" in
        --sezione) [ -n "${2:-}" ] || muori "--sezione vuole un nome (./setup.sh --elenco)"
                   riga_sezione "$2" >/dev/null || muori "Sezione sconosciuta: $2 (./setup.sh --elenco)"
                   SOLO+=("$2"); shift ;;
        --elenco) MOSTRA_ELENCO=1 ;;
        -h|--help) uso; exit 0 ;;
        *) errore "Opzione sconosciuta: $1"; uso; exit 2 ;;
    esac
    shift
done
if [ "$MOSTRA_ELENCO" = 1 ]; then
    elenco
    exit 0
fi

# ---------- via ----------
echo "🚀 agents-linux-setup ($QUI)"
prepara
echo "   Sistema: $DISTRO_NOME — base Ubuntu $BASE_VERSIONE ($BASE_CODENAME), $ARCH"
echo "   Ruolo: $RUOLO — sudo: $([ "$SUDO_OK" = 1 ] && echo si || echo no) — desktop installati: $(desktop_installati)"
echo "   Scelte salvate in $SCELTE"

if [ ${#SOLO[@]} -gt 0 ]; then
    for s in "${SOLO[@]}"; do esegui_sezione "$s" 1; done
else
    for r in "${SEZIONI[@]}"; do esegui_sezione "$(campo "$r" 1)" 0; done
fi

titolo "Riepilogo"
printf '%s\n' "${ESITI[@]}"
[ -s "$STATO_DIR/riepilogo" ] && { echo; cat "$STATO_DIR/riepilogo"; }
riavvio_richiesto && da_fare "Riavvia il PC (sudo reboot): lo chiedono $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ' || echo 'gli aggiornamenti')"
stampa_da_fare_e_admin
echo
echo "🔍 Controllo in qualsiasi momento: $QUI/verifica.sh"

# accessi guidati e strumenti personali rimasti indietro, solo nel giro completo
if [ ${#SOLO[@]} -eq 0 ]; then
    if interattivo && conferma "Fare adesso gli accessi guidati (GitHub, Claude, Codex, Twingate, ...)?" S; then
        bash "$QUI/login.sh" || avviso "login.sh non e' arrivato in fondo: rilancialo quando vuoi."
        if [ -f "$STATO_DIR/strumenti-rinviati" ] && gh auth status >/dev/null 2>&1; then
            titolo "Strumenti personali (rinviati a dopo l'accesso a GitHub)"
            set +e
            ( set -e; strumenti_personali )
            set -e
        fi
    elif [ -f "$STATO_DIR/strumenti-rinviati" ]; then
        info "Dopo gli accessi (./login.sh) rilancia ./setup.sh --sezione agenti per gli strumenti personali."
    fi
    esegui_dopo
fi
echo "🏁 Fatto."
