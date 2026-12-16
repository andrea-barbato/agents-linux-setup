#!/bin/bash
# remote-protections.sh — il PC resta raggiungibile da remoto (Twingate + ssh): non cade per memoria
#   esaurita, dopo un crash del kernel si riavvia da solo e, a richiesta, non si sospende chiudendo il
#   coperchio con l'alimentatore. Sudo.
#
# COME SI ARRIVA AL PC: Twingate (cloud) -> connector Twingate (nel container Docker twingate-*, su questo
#   PC o su un altro della rete) -> sshd di questo PC. Se la memoria si esaurisce e il kernel o earlyoom
#   chiudono il connector, dockerd o la rete, la connessione cade e non si rientra finche' qualcuno non
#   e' davanti al PC.
#
# COSA FA:
#   memoria   oom_score_adj -1000 (mai uccisi per memoria; earlyoom li salta) per docker, NetworkManager,
#             wpa_supplicant (Wi-Fi), systemd-resolved (DNS): drop-in OOMScoreAdjust=-1000 per i
#             prossimi avvii, piu' il valore scritto subito in /proc. Se c'e' Docker, il servizio
#             protect-twingate-oom porta a -1000 anche i container del connector, a ogni loro avvio.
#             Gia' protetti di loro: containerd e i suoi shim, sshd in ascolto (-1000). Le singole
#             sessioni ssh restano a 0 di proposito: il valore passa ai figli, e una shell a -1000
#             renderebbe immortale anche quello che ci lanci dentro.
#   crash     /etc/sysctl.d/90-panic-reboot.conf: kernel.panic = 20 (dopo un panic riavvia in 20 s;
#             il log resta in /var/lib/systemd/pstore) e kernel.hardlockup_panic = 1 (un blocco totale
#             di una CPU diventa un panic, quindi un riavvio). NON softlockup_panic ne' hung_task_panic:
#             scattano anche sotto carico, per blocchi che si riprendono da soli.
#   coperchio con --no-sleep: /etc/systemd/logind.conf.d/90-lid-ac.conf con
#             HandleLidSwitchExternalPower=ignore. Con l'alimentatore il coperchio chiuso non sospende,
#             a batteria si' (PC nello zaino). La sospensione per inattivita' dipende dal desktop: la
#             toglie la sezione remote-access (gsettings o xfconf), non questo script.
#   docker0   con --docker-bip: Docker sempre su 172.17.0.1 ("bip" in /etc/docker/daemon.json), cosi'
#             una risorsa Twingate che punta a 172.17.0.1 (il PC visto dal connector in Docker) non
#             cambia mai. Solo se daemon.json non c'e' ancora; vale dal prossimo riavvio di Docker.
#   Non riavvia nulla: si puo' lanciare anche mentre si e' collegati da remoto.
#
# USO:  ./remote-protections.sh [--no-sleep] [--docker-bip]   applica (idempotente)
#       ./remote-protections.sh --check                       stato, senza sudo e senza modifiche
#       ./remote-protections.sh --help                        l'aiuto
#
# ROLLBACK:
#   sudo rm /etc/sysctl.d/90-panic-reboot.conf && sudo sysctl -w kernel.panic=0 kernel.hardlockup_panic=0
#   sudo rm /etc/systemd/logind.conf.d/90-lid-ac.conf && sudo systemctl reload systemd-logind
#   sudo systemctl disable --now protect-twingate-oom
#   sudo rm /etc/systemd/system/protect-twingate-oom.service /usr/local/sbin/protect-twingate-oom \
#           /etc/systemd/system/{docker,NetworkManager,wpa_supplicant,systemd-resolved}.service.d/90-remote-access-oom.conf
#   sudo systemctl daemon-reload     (i valori in /proc tornano normali al prossimo riavvio)
set -euo pipefail
# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema ("|| true": senza il
# file delle scelte sed fallisce, e con pipefail e set -e lo script uscirebbe qui). Con sudo HOME puo'
# essere quella di root: allora vale LINUX_SETUP_LANG (lo passa il setup) o la lingua del sistema.
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }

usage() {
    if [ "$LINGUA" = it ]; then
        cat <<'EOF'
remote-protections.sh — il PC resta raggiungibile da remoto (Twingate + ssh): non cade per memoria
esaurita, dopo un crash del kernel si riavvia da solo e, a richiesta, non si sospende chiudendo il
coperchio con l'alimentatore. Sudo. Non riavvia nulla: si puo' lanciare anche da remoto.

USO:  ./remote-protections.sh [--no-sleep] [--docker-bip]   applica (idempotente)
      ./remote-protections.sh --check                       stato, senza sudo e senza modifiche
  --no-sleep    con l'alimentatore il coperchio chiuso non sospende (a batteria si')
  --docker-bip  Docker sempre su 172.17.0.1 (solo se /etc/docker/daemon.json non c'e' ancora)
EOF
    else
        cat <<'EOF'
remote-protections.sh — keeps the PC reachable remotely (Twingate + ssh): it does not drop when memory
runs out, after a kernel crash it reboots by itself and, on request, it does not suspend when the lid
is closed on the power adapter. Sudo. It restarts nothing: you can run it while connected remotely.

USAGE:  ./remote-protections.sh [--no-sleep] [--docker-bip]   applies (idempotent)
        ./remote-protections.sh --check                       state, without sudo and without changes
  --no-sleep    on the power adapter, closing the lid does not suspend (on battery it does)
  --docker-bip  Docker always on 172.17.0.1 (only if /etc/docker/daemon.json does not exist yet)
EOF
    fi
}

CHECK_ONLY=0
NO_SLEEP=0
DOCKER_BIP_PIN=0
for a in "$@"; do
    case "$a" in
        --check) CHECK_ONLY=1 ;;
        --no-sleep) NO_SLEEP=1 ;;
        --docker-bip) DOCKER_BIP_PIN=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "$(t "Usage" "Uso"): $0 [--check] [--no-sleep] [--docker-bip] (--help)"; exit 2 ;;
    esac
done

UNITS=(docker NetworkManager wpa_supplicant systemd-resolved)
DROPIN_NAME="90-remote-access-oom.conf"
WATCHER_BIN="/usr/local/sbin/protect-twingate-oom"
WATCHER_UNIT="/etc/systemd/system/protect-twingate-oom.service"
LID_DROPIN="/etc/systemd/logind.conf.d/90-lid-ac.conf"
PANIC_CONF="/etc/sysctl.d/90-panic-reboot.conf"
DOCKER_BIP="172.17.0.1/16"
DOCKER_DAEMON_JSON="/etc/docker/daemon.json"
FAILED=0

unit_exists() { systemctl cat "$1.service" >/dev/null 2>&1; }
unit_pids() { cat "/sys/fs/cgroup$(systemctl show -p ControlGroup --value "$1.service")/cgroup.procs" 2>/dev/null || true; }
has_docker() { command -v docker >/dev/null 2>&1 && unit_exists docker; }

twingate_containers() {
    docker ps --format '{{.ID}} {{.Names}} {{.Image}}' 2>/dev/null \
        | awk '$2 ~ /^twingate-/ || $3 ~ /^twingate\/connector/ { print $1 }' || true
}

container_pids() {
    local pid
    pid=$(docker inspect -f '{{.State.Pid}}' "$1" 2>/dev/null) || return 0
    [ "${pid:-0}" -gt 0 ] || return 0
    cat "/sys/fs/cgroup$(cut -d: -f3- "/proc/$pid/cgroup")/cgroup.procs" 2>/dev/null || true
}

# una riga per servizio o container; errore se un processo non e' a -1000
show_pids() {
    local label="$1" p adj comm lines="" all=1 mark="✅"
    shift
    for p in "$@"; do
        adj=$(cat "/proc/$p/oom_score_adj" 2>/dev/null) || continue
        comm=$(cat "/proc/$p/comm" 2>/dev/null) || continue
        lines+="$comm $adj"$'\n'
        [ "$adj" = "-1000" ] || all=0
    done
    if [ -z "$lines" ]; then
        echo "   ⚠️ $label: $(t "no process found" "nessun processo trovato")"
        return
    fi
    if [ "$all" -eq 0 ]; then
        mark="❌"
        FAILED=1
    fi
    printf '   %s %-27s %s\n' "$mark" "$label" "$(printf '%s' "$lines" | sort | uniq -c \
        | awk '{ printf "%s%s%s=%s", sep, $2, ($1 > 1 ? " x" $1 : ""), $3; sep = ", " }')"
}

lid_prop() { busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager "$1" 2>/dev/null | sed 's/^s "\(.*\)"$/\1/'; }

report() {
    local u c name cfg panic hard ac battery now pinned
    FAILED=0
    echo "🔍 $(t "Remote access: out of memory, kernel crash, lid" "Accesso remoto: memoria esaurita, crash del kernel, coperchio")"
    for u in "${UNITS[@]}"; do
        unit_exists "$u" || continue
        # shellcheck disable=SC2046
        show_pids "$u.service" $(unit_pids "$u")
        cfg=$(systemctl show -p OOMScoreAdjust --value "$u.service")
        if [ "$cfg" != "-1000" ]; then
            echo "      ↳ ❌ $(t "at the next starts it would go back to $cfg" "ai prossimi avvii tornerebbe a $cfg")"
            FAILED=1
        fi
    done
    if has_docker; then
        for c in $(twingate_containers); do
            name=$(docker inspect -f '{{.Name}}' "$c")
            # shellcheck disable=SC2046
            show_pids "${name#/}" $(container_pids "$c")
        done
        if systemctl is-active --quiet protect-twingate-oom && systemctl is-enabled --quiet protect-twingate-oom 2>/dev/null; then
            echo "   ✅ protect-twingate-oom $(t "active (protects the Twingate connectors also when they restart)" \
                "attivo (protegge i connector Twingate anche quando ripartono)")"
        else
            echo "   ❌ protect-twingate-oom $(t "not active" "non attivo")"
            FAILED=1
        fi
    fi
    # shellcheck disable=SC2046
    show_pids "$(t "sshd listening" "sshd in ascolto")" $(pgrep -f '^sshd: .*\[listener\]' || true)
    panic=$(sysctl -n kernel.panic 2>/dev/null || echo "?")
    hard=$(sysctl -n kernel.hardlockup_panic 2>/dev/null || echo "?")
    if [ "$panic" = "20" ] && [ -f "$PANIC_CONF" ]; then
        echo "   ✅ $(t "kernel crash: reboots by itself after 20 s" "crash del kernel: riavvio da solo dopo 20 s") (hardlockup_panic=$hard)"
    else
        echo "   ❌ $(t "kernel crash: the PC stays stuck" "crash del kernel: il PC resta fermo") (kernel.panic=$panic)"
        FAILED=1
    fi
    ac=$(lid_prop HandleLidSwitchExternalPower)
    battery=$(lid_prop HandleLidSwitch)
    if [ "$ac" = "ignore" ]; then
        echo "   ✅ $(t "lid closed on the power adapter: no suspend (on battery: ${battery:-?})" \
            "coperchio chiuso con l'alimentatore: nessuna sospensione (a batteria: ${battery:-?})")"
    elif [ "$NO_SLEEP" -eq 1 ]; then
        echo "   ❌ $(t "lid closed on the power adapter" "coperchio chiuso con l'alimentatore"): ${ac:-${battery:-?}}"
        FAILED=1
    else
        echo "   ℹ️ $(t "lid closed on the power adapter" "coperchio chiuso con l'alimentatore"): ${ac:-${battery:-?}}" \
            "($(t "normal for a PC that is not a server" "normale per un PC che non fa da server"))"
    fi
    if [ -f "$DOCKER_DAEMON_JSON" ] || [ "$DOCKER_BIP_PIN" -eq 1 ]; then
        now=$(ip -4 -o addr show docker0 2>/dev/null | awk '{print $4}' || true)
        pinned=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("bip",""))' "$DOCKER_DAEMON_JSON" 2>/dev/null || true)
        if [ "$pinned" = "$DOCKER_BIP" ]; then
            echo "   ✅ $(t "Docker pinned to 172.17.0.1 (now docker0=${now:-?})" "Docker fissato su 172.17.0.1 (adesso docker0=${now:-?})")"
        else
            echo "   ℹ️ Docker: docker0=${now:-?}, $(t "pinned bip" "bip fissato")=${pinned:-no}"
        fi
    fi
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    report
    exit "$FAILED"
fi

sudo -v
echo "🛡️ 1. $(t "Remote access services to oom_score_adj -1000 (without restarting them)..." \
    "Servizi dell'accesso remoto a oom_score_adj -1000 (senza riavviarli)...")"
for u in "${UNITS[@]}"; do
    unit_exists "$u" || continue
    sudo mkdir -p "/etc/systemd/system/$u.service.d"
    printf '[Service]\n# accesso remoto: mai ucciso per memoria esaurita (agents-pc-setup/tools/remote-protections.sh)\nOOMScoreAdjust=-1000\n' \
        | sudo tee "/etc/systemd/system/$u.service.d/$DROPIN_NAME" >/dev/null
    for p in $(unit_pids "$u"); do
        echo -1000 | sudo tee "/proc/$p/oom_score_adj" >/dev/null 2>&1 || true
    done
    echo "✅ $u.service"
done
sudo systemctl daemon-reload

if has_docker; then
    echo "🔌 2. $(t "Twingate containers: protect-twingate-oom service..." "Container Twingate: servizio protect-twingate-oom...")"
    sudo tee "$WATCHER_BIN" >/dev/null <<'EOF'
#!/bin/bash
# Scritto da agents-pc-setup/tools/remote-protections.sh: porta a oom_score_adj -1000 i processi dei
# container del connector Twingate (nome twingate-* o immagine twingate/connector), subito e a ogni avvio.
set -u
protect() {
    local info name image pid p
    info=$(docker inspect -f '{{.Name}} {{.Config.Image}} {{.State.Pid}}' "$1" 2>/dev/null) || return 0
    read -r name image pid <<<"$info"
    [[ $name == /twingate-* || $image == twingate/connector* ]] || return 0
    [ "${pid:-0}" -gt 0 ] || return 0
    for p in $(cat "/sys/fs/cgroup$(cut -d: -f3- "/proc/$pid/cgroup")/cgroup.procs" 2>/dev/null); do
        { echo -1000 > "/proc/$p/oom_score_adj"; } 2>/dev/null || true
    done
    echo "oom_score_adj -1000: ${name#/} (pid $pid)"
}
for c in $(docker ps -q); do protect "$c"; done
# se dockerd si riavvia il flusso si chiude: lo script esce e systemd lo rilancia
docker events --filter type=container --filter event=start --format '{{.Actor.ID}}' \
    | while read -r c; do protect "$c"; done
EOF
    sudo chmod 755 "$WATCHER_BIN"
    sudo tee "$WATCHER_UNIT" >/dev/null <<EOF
[Unit]
Description=$(t "Twingate connector never killed when memory runs out (oom_score_adj -1000)" \
    "Connector Twingate mai ucciso per memoria esaurita (oom_score_adj -1000)")
Wants=docker.service
After=docker.service
StartLimitIntervalSec=0

[Service]
ExecStart=$WATCHER_BIN
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
    sudo systemctl daemon-reload
    sudo systemctl enable protect-twingate-oom.service >/dev/null 2>&1
    sudo systemctl restart protect-twingate-oom.service
else
    echo "ℹ️ 2. $(t "Docker is not installed: no service for the connector." "Docker non c'e': niente servizio per il connector.")"
fi

echo "🔁 3. $(t "Kernel crash: reboot by itself after 20 seconds..." "Crash del kernel: riavvio da solo dopo 20 secondi...")"
sudo tee "$PANIC_CONF" >/dev/null <<'EOF'
# Scritto da agents-pc-setup/tools/remote-protections.sh: rilancialo per aggiornarlo.
# Dopo un crash del kernel (panic) riavvia da solo in 20 secondi: il PC torna raggiungibile senza
# nessuno davanti. Il log del crash resta in /var/lib/systemd/pstore.
kernel.panic = 20
# Un blocco totale di una CPU (hard lockup) diventa un panic, quindi un riavvio. NON softlockup_panic
# ne' hung_task_panic: scattano anche sotto carico, per blocchi che si riprendono da soli.
kernel.hardlockup_panic = 1
EOF
sudo sysctl -q -p "$PANIC_CONF" 2>/dev/null || sudo sysctl -q -w kernel.panic=20

if [ "$NO_SLEEP" -eq 1 ]; then
    echo "💻 4. $(t "Lid closed on the power adapter: no suspend..." "Coperchio chiuso con l'alimentatore: nessuna sospensione...")"
    sudo mkdir -p "$(dirname "$LID_DROPIN")"
    sudo tee "$LID_DROPIN" >/dev/null <<'EOF'
[Login]
# Con l'alimentatore il coperchio chiuso non sospende: il PC resta raggiungibile da remoto
# (agents-pc-setup/tools/remote-protections.sh). A batteria vale HandleLidSwitch, cioe' suspend.
HandleLidSwitchExternalPower=ignore
EOF
    # rilegge la configurazione senza chiudere le sessioni
    sudo systemctl reload systemd-logind 2>/dev/null || sudo systemctl kill -s HUP systemd-logind
fi

if [ "$DOCKER_BIP_PIN" -eq 1 ] && has_docker; then
    echo "🐳 5. $(t "Docker always on 172.17.0.1..." "Docker sempre su 172.17.0.1...")"
    if [ ! -f "$DOCKER_DAEMON_JSON" ]; then
        TMP_JSON="$(mktemp)"
        printf '{ "bip": "%s" }\n' "$DOCKER_BIP" > "$TMP_JSON"
        # un daemon.json sbagliato impedirebbe a Docker (e al connector) di partire: prima si controlla
        if dockerd --validate --config-file "$TMP_JSON" >/dev/null 2>&1; then
            sudo install -d -m 0755 "$(dirname "$DOCKER_DAEMON_JSON")"
            sudo install -m 0644 "$TMP_JSON" "$DOCKER_DAEMON_JSON"
            echo "✅ $(t "$DOCKER_DAEMON_JSON written: it applies from the next Docker restart (not restarting it now)." \
                "$DOCKER_DAEMON_JSON scritto: vale dal prossimo riavvio di Docker (non lo riavvio adesso).")"
        else
            echo "❌ $(t "Invalid configuration for this Docker: not writing it." "Configurazione non valida per questo Docker: non la scrivo.")"
        fi
        rm -f "$TMP_JSON"
    elif python3 -c 'import json,sys; sys.exit(json.load(open(sys.argv[1])).get("bip") != sys.argv[2])' "$DOCKER_DAEMON_JSON" "$DOCKER_BIP" 2>/dev/null; then
        echo "✅ $(t "bip already pinned in $DOCKER_DAEMON_JSON." "bip gia' fissato in $DOCKER_DAEMON_JSON.")"
    else
        echo "⚠️ $(t "$DOCKER_DAEMON_JSON has other settings: not touching it. Add by hand \"bip\": \"$DOCKER_BIP\"," \
            "$DOCKER_DAEMON_JSON ha altre impostazioni: non lo tocco. Aggiungi a mano \"bip\": \"$DOCKER_BIP\",")"
        echo "   $(t "then check with" "poi controlla con"): sudo dockerd --validate --config-file $DOCKER_DAEMON_JSON"
    fi
fi

# il servizio applica il valore appena parte: aspetta al massimo 10 s
if has_docker; then
    for _ in $(seq 20); do
        done_all=1
        for c in $(twingate_containers); do
            for p in $(container_pids "$c"); do
                [ "$(cat "/proc/$p/oom_score_adj" 2>/dev/null)" = "-1000" ] || done_all=0
            done
        done
        [ "$done_all" -eq 1 ] && break
        sleep 0.5
    done
fi

echo "------------------------------------------------"
report
echo "------------------------------------------------"
if [ "$FAILED" -eq 0 ]; then
    echo "✅ $(t "Remote access protected." "Accesso remoto protetto.")"
else
    echo "⚠️ $(t "Something is wrong (see above). Service log" "Qualcosa non va (vedi sopra). Log del servizio"): journalctl -u protect-twingate-oom -n 20"
fi
exit "$FAILED"
