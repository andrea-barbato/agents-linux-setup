#!/bin/bash
# setup.sh — prepara un PC Ubuntu (22.04, 24.04, 26.04) o una derivata (Xubuntu, Linux Mint, ...):
# programmi, protezioni, tmux, accesso remoto (Twingate o Tailscale, icone dei PC remoti) e agent da
# terminale.
#
# Prima domanda: la lingua (English / Italiano); poi "Prima di iniziare" (distribuzioni supportate,
# cifratura del disco, cavo, BIOS), poi il ruolo e il profilo (remoto, postazione, entrambi: le sezioni
# fuori dal profilo sono extra, chieste con il no). Due ruoli: pc (portatile o fisso con il
# desktop XFCE) e server (senza schermo, raggiunto da remoto; anche SENZA sudo: allora fa solo la parte
# nella home e stampa i comandi per l'admin).
# Ogni sezione prima chiede se farla; le risposte restano in ~/.config/agents-pc-setup/scelte, cosi' un
# secondo giro non richiede niente. Rilanciabile: quello che e' gia' a posto non viene toccato.
# Alla fine: riepilogo, accessi guidati (login.sh) e, se c'e', ~/.config/agents-pc-setup/after.sh.
#
# Uso:  ./setup.sh                    tutte le sezioni del ruolo
#       ./setup.sh --section NOME     solo quella sezione (si puo' ripetere)
#       ./setup.sh --ask              richiede anche le scelte gia' salvate (lingua compresa)
#       ./setup.sh --defaults         nessuna domanda: scelte salvate o, se mancano, le predefinite
#       ./setup.sh --profile P        profilo senza domanda: remoto, postazione, entrambi
#       ./setup.sh --role pc|server   ruolo senza domanda
#       ./setup.sh --no-sudo          solo la parte nella home, anche se sudo c'e'
#       ./setup.sh --lang en|it       lingua senza domanda (resta salvata)
#       ./setup.sh --list             sezioni e scelte salvate, poi esce
#       ./setup.sh --help
set -euo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
. "$QUI/lib/common.sh"
for f in "$QUI"/sections/[0-9][0-9]-*.sh; do
    # shellcheck disable=SC1090
    . "$f"
done

# nome|ruoli|profili in cui e' di base (R remoto, P postazione; - extra)|description|descrizione
# Fuori dal profilo una sezione e' un extra: la domanda parte da "no" (una risposta salvata vince).
SEZIONI=(
    "base|pc server|RP|updates, basic tools, no snap, GitHub CLI, HWE kernel|aggiornamenti, strumenti di base, niente snap, GitHub CLI, kernel HWE"
    "desktop|pc|-|XFCE in the Ubuntu style: panel, theme, ~/.xsessionrc (PCs with little RAM, XFCE users)|XFCE in stile Ubuntu: pannello, tema, ~/.xsessionrc (PC con poca RAM, chi usa XFCE)"
    "browser|pc|-|Google Chrome, Firefox and Edge|Google Chrome, Firefox ed Edge"
    "terminal|pc server|RP|tmux: mouse, clipboard, session at boot, restore|tmux: mouse, appunti, sessione all'accensione, ripristino"
    "protections|pc server|R|memory exhaustion (zram, earlyoom), defences for the agents, NVIDIA|memoria esaurita (zram, earlyoom), difese per gli agent, NVIDIA"
    "remote-access|pc server|RP|remoto: ssh with keys, a way in, no sleep; postazione: network clients, remote PC icons|remoto: ssh con le chiavi, una strada per entrare, niente sospensione; postazione: client di rete, icone dei PC remoti"
    "agents|pc server|RP|which agents (Claude Code, Codex, agy: zero, one or more), the global rules; remoto: the personal tools|quali agent (Claude Code, Codex, agy: nessuno, uno o piu'), le regole globali; remoto: gli strumenti personali"
    "programs|pc server|-|development, PostgreSQL, Azure and Kubernetes, office, Discord, API clients|sviluppo, PostgreSQL, Azure e Kubernetes, ufficio, Discord, client API"
    "remote-desktop|server|-|light desktop over VNC, off until needed|desktop leggero via VNC, spento finche' non serve"
)

uso() {
    if [ "$LINGUA" = it ]; then
        cat <<'EOF'
setup.sh — prepara un PC Ubuntu (22.04, 24.04, 26.04) o una derivata: programmi, protezioni, tmux,
accesso remoto e agent da terminale. Chiede la lingua, il ruolo, poi una sezione alla volta.

Uso:  ./setup.sh                    tutte le sezioni del ruolo
      ./setup.sh --section NOME     solo quella sezione (si puo' ripetere; nomi: ./setup.sh --list)
      ./setup.sh --ask              richiede anche le scelte gia' salvate (lingua compresa)
      ./setup.sh --defaults         nessuna domanda: scelte salvate o, se mancano, le predefinite
      ./setup.sh --profile P        profilo senza domanda: remoto, postazione, entrambi
      ./setup.sh --role pc|server   ruolo senza domanda
      ./setup.sh --no-sudo          solo la parte nella home, anche se sudo c'e'
      ./setup.sh --lang en|it       lingua senza domanda (resta salvata)
      ./setup.sh --list             sezioni e scelte salvate, poi esce
EOF
    else
        cat <<'EOF'
setup.sh — prepares an Ubuntu PC (22.04, 24.04, 26.04) or a derivative: programs, protections, tmux,
remote access and terminal agents. It asks the language, the role, then one section at a time.

Usage: ./setup.sh                    all the sections of the role
       ./setup.sh --section NAME     only that section (can be repeated; names: ./setup.sh --list)
       ./setup.sh --ask              asks again also the saved choices (language included)
       ./setup.sh --defaults         no questions: saved choices or, when missing, the defaults
       ./setup.sh --profile P        profile without asking: remoto, postazione, entrambi
       ./setup.sh --role pc|server   role without asking
       ./setup.sh --no-sudo          only the part in your home folder, even if sudo is there
       ./setup.sh --lang en|it       language without asking (it stays saved)
       ./setup.sh --list             sections and saved choices, then exits
EOF
    fi
}

campo() {  # $1 riga di SEZIONI, $2 numero del campo
    echo "$1" | cut -d'|' -f"$2"
}
descrizione_sezione() { t "$(campo "$1" 4)" "$(campo "$1" 5)"; }
# la sezione e' di base per il profilo di questo PC?
di_base() {  # $1 riga di SEZIONI
    local p
    p="$(campo "$1" 3)"
    { profilo_remoto && [[ "$p" == *R* ]]; } || { profilo_postazione && [[ "$p" == *P* ]]; }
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
    t "Sections (name — roles — base in the profile, or extra — what it does):" "Sezioni (nome — ruoli — di base nel profilo, o extra — cosa fa):"; echo
    for r in "${SEZIONI[@]}"; do
        printf '  %-15s %-10s %-6s %s\n' "$(campo "$r" 1)" "$(campo "$r" 2)" "$(campo "$r" 3 | sed 's/R/remoto /; s/P/postazione/; s/^-$/extra/')" "$(descrizione_sezione "$r")"
    done
    echo
    if [ -s "$SCELTE" ]; then
        t "Saved choices ($SCELTE):" "Scelte salvate ($SCELTE):"; echo
        sed 's/^/  /' "$SCELTE"
    else
        t "No saved choice yet ($SCELTE)." "Nessuna scelta salvata ancora ($SCELTE)."; echo
    fi
}

ESITI=()

# esegui_sezione NOME FORZATA(0|1)
esegui_sezione() {
    local nome="$1" forzata="$2" r def descr rc
    r="$(riga_sezione "$nome")" || muori "Unknown section: $nome (./setup.sh --list)" "Sezione sconosciuta: $nome (./setup.sh --list)"
    descr="$(descrizione_sezione "$r")"
    # le sezioni di un altro ruolo si saltano in silenzio, se non sono chieste per nome
    [[ " $(campo "$r" 2) " == *" $RUOLO "* ]] || [ "$forzata" = 1 ] || return 0
    titolo "Section $nome — $descr" "Sezione $nome — $descr"
    if [[ " $(campo "$r" 2) " != *" $RUOLO "* ]]; then
        avviso "The section $nome is meant for the role $(campo "$r" 2), this PC is $RUOLO: doing it anyway." \
               "La sezione $nome e' pensata per il ruolo $(campo "$r" 2), questo PC e' $RUOLO: la faccio lo stesso."
    fi
    if [ "$forzata" != 1 ]; then
        if di_base "$r"; then
            def=S
            if ! chiedi_sn "section.$nome" "Do the section $nome?" "Fare la sezione $nome?" "$def"; then
                ESITI+=("⏭️  $nome: $(t skipped saltata)")
                return 0
            fi
        elif ! chiedi_sn "section.$nome" "Extra: do the section $nome? ($descr)" "Extra: fare la sezione $nome? ($descr)" N; then
            ESITI+=("⏭️  $nome: $(t skipped saltata)")
            return 0
        fi
    fi
    # in una subshell: un errore ferma la sezione, non tutto il setup
    set +e
    ( set -e; "sezione_${nome//-/_}" )
    rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        ESITI+=("✅ $nome")
    else
        ESITI+=("❌ $nome: $(t "stopped by an error (code $rc): run ./setup.sh --section $nome again" \
                              "interrotta da un errore (codice $rc): rilancia ./setup.sh --section $nome")")
    fi
}

# il file after.sh dello strato privato (o dopo.sh, il nome di prima): solo se e' tuo e nessun altro puo' scriverlo
esegui_dopo() {
    local dopo="$CONFIG_DIR/after.sh"
    [ -f "$dopo" ] || dopo="$CONFIG_DIR/dopo.sh"
    [ -f "$dopo" ] || return 0
    titolo "Steps of the private layer ($dopo)" "Passi del livello privato ($dopo)"
    if [ "$(stat -c %u "$dopo")" != "$(id -u)" ] || [ -n "$(find "$dopo" -perm /022 2>/dev/null)" ]; then
        avviso "$dopo is not yours or others can change it: not running it (chmod 700 $dopo)." \
               "$dopo non e' tuo o altri possono modificarlo: non lo eseguo (chmod 700 $dopo)."
        return 0
    fi
    set +e
    LINUX_SETUP_DIR="$QUI" LINUX_SETUP_ROLE="$RUOLO" LINUX_SETUP_SUDO="$SUDO_OK" \
        LINUX_SETUP_BASE="$BASE_CODENAME" bash "$dopo"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        ok "${dopo##*/} done" "${dopo##*/} completato"
    else
        avviso "${dopo##*/} ended with code $rc" "${dopo##*/} e' finito con il codice $rc"
    fi
}

# ---------- argomenti ----------
SOLO=()
MOSTRA_ELENCO=0
leggi_opzioni_comuni "$@"
set -- ${ARGOMENTI_RESTANTI[@]+"${ARGOMENTI_RESTANTI[@]}"}
while [ $# -gt 0 ]; do
    case "$1" in
        --section) [ -n "${2:-}" ] || muori "--section needs a name (./setup.sh --list)" "--section vuole un nome (./setup.sh --list)"
                   riga_sezione "$2" >/dev/null || muori "Unknown section: $2 (./setup.sh --list)" "Sezione sconosciuta: $2 (./setup.sh --list)"
                   SOLO+=("$2"); shift ;;
        --list) MOSTRA_ELENCO=1 ;;
        -h|--help) uso; exit 0 ;;
        *) errore "Unknown option: $1" "Opzione sconosciuta: $1"; uso; exit 2 ;;
    esac
    shift
done
if [ "$MOSTRA_ELENCO" = 1 ]; then
    elenco
    exit 0
fi

# ---------- prima di iniziare ----------
# il disco con / e' cifrato (LUKS, anche sotto LVM)? 0 si', 1 no, 2 non si sa (per esempio ZFS)
disco_cifrato() {
    local src
    src="$(findmnt -nvo SOURCE / 2>/dev/null)" || return 2
    [[ "$src" == /dev/* ]] || return 2
    lsblk -nrso TYPE "$src" 2>/dev/null | grep -qx crypt && return 0
    return 1
}
# una scheda di rete via cavo (non Wi-Fi, non virtuale) con il cavo attaccato?
rete_via_cavo() {
    local i
    for i in /sys/class/net/*; do
        [ -e "$i/device" ] || continue
        [ -d "$i/wireless" ] && continue
        [ "$(cat "$i/carrier" 2>/dev/null)" = 1 ] && return 0
    done
    return 1
}
# Distribuzioni supportate e controlli per un PC da raggiungere da remoto. Alla prima volta (o con --ask)
# aspetta Invio: e' il momento di fermarsi se, per esempio, il disco e' cifrato.
prima_di_iniziare() {
    local r
    titolo "Before you start" "Prima di iniziare"
    echo "🐧 $(t "Supported: Ubuntu 22.04, 24.04 and 26.04, or a derivative (Xubuntu, Kubuntu, Linux Mint 21/22," \
                 "Supportate: Ubuntu 22.04, 24.04 e 26.04, o una derivata (Xubuntu, Kubuntu, Linux Mint 21/22,")"
    echo "   $(t "Pop!_OS, ...). Debian and LMDE not yet." "Pop!_OS, ...). Debian e LMDE non ancora.")"
    rileva_distro
    ok "This PC: $DISTRO_NOME (Ubuntu base $BASE_VERSIONE, $ARCH)" "Questo PC: $DISTRO_NOME (base Ubuntu $BASE_VERSIONE, $ARCH)"
    echo
    echo "🏠 $(t "For a PC to reach remotely (the one that stays at home, or a laptop you also use as a server):" \
                 "Per un PC da raggiungere da remoto (quello che resta a casa, o un portatile usato anche da server):")"
    r=0; disco_cifrato || r=$?
    case "$r" in
        0) avviso "Disk encryption: ON. At every boot (also after an automatic reboot) the PC waits for the" \
                  "Cifratura del disco: SI'. A ogni accensione (anche dopo un riavvio automatico) il PC aspetta la"
           echo "   $(t "password, and remotely nobody can type it: for a PC to reach remotely, reinstall without it." \
                       "password, e da remoto nessuno puo' scriverla: per un PC da raggiungere da remoto, reinstalla senza.")" ;;
        1) ok "Disk encryption: off (after a reboot it comes back by itself)." \
              "Cifratura del disco: no (dopo un riavvio torna raggiungibile da solo)." ;;
        *) info "Disk encryption: cannot tell (/ is not on a normal disk). If it asks a password at boot, remotely nobody can type it." \
                "Cifratura del disco: non riesco a capirlo (/ non e' su un disco normale). Se all'avvio chiede una password, da remoto nessuno puo' scriverla." ;;
    esac
    if rete_via_cavo; then
        ok "Network: cable connected." "Rete: cavo collegato."
    else
        info "Network: no cable. For a desktop PC reached remotely the cable is better (Wi-Fi can drop)." \
             "Rete: niente cavo. Per un fisso raggiunto da remoto meglio il cavo (il Wi-Fi puo' cadere)."
    fi
    info "BIOS/UEFI (check it yourself): \"Restore on AC Power Loss\" → \"Power On\", so after a blackout it turns on by itself." \
         "BIOS/UEFI (controllalo tu): \"Restore on AC Power Loss\" → \"Power On\", cosi' dopo un blackout si riaccende da solo."
    echo "   $(t "Laptop used only in front of you: you can skip these three." "Portatile usato solo davanti: queste tre puoi saltarle.")"
    if [ -t 0 ] && [ "$PREDEFINITE" != 1 ] && { [ "$CHIEDI_DI_NUOVO" = 1 ] || ! grep -qs '^section\.' "$SCELTE"; }; then
        echo
        read -r -p "$(t "Enter to continue, Ctrl+C to stop " "Invio per continuare, Ctrl+C per fermarti ")" _ || true
    fi
}

# ---------- via ----------
scegli_lingua
echo "🚀 $NOME_PROGETTO ($QUI)"
# all'inizio del giro completo, e alla prima volta anche con --section
if [ ${#SOLO[@]} -eq 0 ] || ! grep -qs '^section\.' "$SCELTE"; then
    prima_di_iniziare
fi
prepara
echo "   $(t System Sistema): $DISTRO_NOME — $(t "Ubuntu base" "base Ubuntu") $BASE_VERSIONE ($BASE_CODENAME), $ARCH"
echo "   $(t Profile Profilo): $PROFILO — $(t Role Ruolo): $RUOLO — sudo: $(si_no "$SUDO_OK") — $(t "installed desktops" "desktop installati"): $(desktop_installati)"
echo "   $(t "Choices saved in" "Scelte salvate in") $SCELTE ($(t language lingua): $LINGUA, --lang en|it $(t "to change it" "per cambiarla"))"

if [ ${#SOLO[@]} -gt 0 ]; then
    for s in "${SOLO[@]}"; do esegui_sezione "$s" 1; done
else
    for r in "${SEZIONI[@]}"; do esegui_sezione "$(campo "$r" 1)" 0; done
fi
# global rules for Claude Code, Codex and agy (English; sudo only in a tmux window): last, after the agents
bash "$QUI/tools/agent-rules.sh" | sed 's/^/   /' || true

titolo "Summary" "Riepilogo"
printf '%s\n' "${ESITI[@]}"
[ -s "$STATO_DIR/riepilogo" ] && { echo; cat "$STATO_DIR/riepilogo"; }
if riavvio_richiesto; then
    pacchetti="$(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ')"
    da_fare "Reboot the PC (sudo reboot): ${pacchetti:-the updates} ask for it" \
            "Riavvia il PC (sudo reboot): lo chiedono ${pacchetti:-gli aggiornamenti}"
fi
stampa_da_fare_e_admin
echo
echo "🔍 $(t "Check at any time:" "Controllo in qualsiasi momento:") $QUI/verify.sh"

# accessi guidati e strumenti personali rimasti indietro, solo nel giro completo
if [ ${#SOLO[@]} -eq 0 ]; then
    if interattivo && conferma "Do the guided logins now (GitHub, Claude, Codex, Twingate, Tailscale, ...)?" \
                               "Fare adesso gli accessi guidati (GitHub, Claude, Codex, Twingate, Tailscale, ...)?" S; then
        bash "$QUI/login.sh" || avviso "login.sh did not get to the end: run it again when you want." \
                                       "login.sh non e' arrivato in fondo: rilancialo quando vuoi."
        if [ -f "$STATO_DIR/strumenti-rinviati" ] && gh auth status >/dev/null 2>&1; then
            titolo "Personal tools (postponed until after the GitHub login)" "Strumenti personali (rinviati a dopo l'accesso a GitHub)"
            set +e
            ( set -e; strumenti_personali )
            set -e
        fi
    elif [ -f "$STATO_DIR/strumenti-rinviati" ]; then
        info "After the logins (./login.sh) run ./setup.sh --section agents again for the personal tools." \
             "Dopo gli accessi (./login.sh) rilancia ./setup.sh --section agents per gli strumenti personali."
    fi
    esegui_dopo
fi
echo "🏁 $(t Done. Fatto.)"
