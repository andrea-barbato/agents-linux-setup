#!/bin/bash
# 06-accesso-remoto.sh — raggiungere il PC da remoto e non perderlo:
#   - sshd con il solo accesso a chiave (niente password), se in ~/.ssh/authorized_keys c'e' una chiave;
#   - client Twingate dal repository ufficiale (lo colleghi poi con login.sh);
#   - protezioni (strumenti/protezioni-remoto.sh): sshd, rete, Docker e connector mai uccisi per memoria
#     esaurita; riavvio da solo dopo un crash del kernel; a richiesta, niente sospensione con
#     l'alimentatore (coperchio e inattivita', per ogni desktop installato);
#   - a richiesta, il connector Twingate in Docker su questo PC: qui si prepara (Docker e il comando
#     twingate-connector), i token li incolli tu al passo degli accessi (login.sh), mai su una riga di comando;
#   - sblocca-portachiavi, se c'e' gnome-keyring; Remmina sul pc, per i desktop remoti dei server.
# Da sola: ./sezioni/06-accesso-remoto.sh [--chiedi] [--predefinite] [--senza-sudo] [--ruolo pc|server]

# shellcheck source=../lib/comune.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/comune.sh"

SSHD_DROPIN=/etc/ssh/sshd_config.d/05-agents-linux-setup.conf

# ---------- ssh ----------
chiavi_autorizzate() { [ -s "$HOME/.ssh/authorized_keys" ] && grep -qE '^(ssh-|ecdsa-|sk-)' "$HOME/.ssh/authorized_keys"; }

ssh_server() {
    local conf tmp servizio=ssh
    if ! installato openssh-server; then
        chiedi_sn accesso.ssh "Installare il server ssh (openssh-server)?" S || return 0
        installa_pacchetti openssh-server
        installato openssh-server || return 0
    fi
    if [ "$SUDO_OK" = 1 ]; then
        systemctl is-enabled --quiet ssh.socket 2>/dev/null && servizio=ssh.socket
        systemctl is-enabled --quiet "$servizio" 2>/dev/null || sudo systemctl enable --now "$servizio"
    fi
    if ! chiavi_autorizzate; then
        info "In ~/.ssh/authorized_keys non c'e' nessuna chiave: per ora l'accesso con la password resta."
        da_fare "Dal tuo PC: ssh-copy-id $USER@$(hostname -s), poi ./setup.sh --sezione accesso-remoto per togliere le password"
        return 0
    fi
    # Il primo valore letto vince: il file deve venire prima di 50-cloud-init.conf (che sui server
    # cloud riaccende le password). Le sessioni gia' aperte non cadono.
    conf="# Scritto da agents-linux-setup (sezione accesso-remoto): solo chiavi, niente password ne' root.
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no"
    if [ -f "$SSHD_DROPIN" ] && [ "$(cat "$SSHD_DROPIN")" = "$conf" ]; then
        ok "ssh: solo accesso a chiave (gia' configurato)"
        return 0
    fi
    chiedi_sn accesso.solo-chiavi "ssh: togliere l'accesso con la password (resta solo la chiave)?" S || return 0
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "printf '%s\\n' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' | sudo tee $SSHD_DROPIN && sudo sshd -t && sudo systemctl reload ssh"
        return 0
    fi
    if ! grep -qsE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/\*\.conf' /etc/ssh/sshd_config; then
        avviso "/etc/ssh/sshd_config non legge sshd_config.d: non tocco ssh (aggiungi a mano PasswordAuthentication no)."
        return 0
    fi
    tmp="$(mktemp)"
    printf '%s\n' "$conf" > "$tmp"
    sudo install -m 0644 "$tmp" "$SSHD_DROPIN"
    rm -f "$tmp"
    if ! sudo sshd -t; then
        sudo rm -f "$SSHD_DROPIN"
        avviso "Configurazione di ssh non valida: tolta, ssh resta com'era."
        return 0
    fi
    systemctl is-active --quiet ssh && sudo systemctl reload ssh
    ok "ssh: solo accesso a chiave ($SSHD_DROPIN)"
}

# ---------- Twingate ----------
twingate_client() {
    if ha twingate; then
        ok "Client Twingate gia' installato"
        return 0
    fi
    info "Client Twingate: serve per raggiungere gli altri PC della tua rete Twingate (e farsi raggiungere"
    info "come client). Il connector, cioe' la porta d'ingresso verso questo PC, e' una domanda a parte."
    chiedi_sn accesso.twingate "Installare il client Twingate?" S || return 0
    # Il repository dello script ufficiale (binaries.twingate.com/client/linux/install.sh), ma con la
    # chiave in /etc/apt/keyrings e senza eseguire script scaricati come root.
    aggiungi_repo twingate https://packages.twingate.com/apt/gpg.key https://packages.twingate.com/apt/ "*" "*"
    installa_pacchetti twingate
    ha twingate && da_fare "Collega Twingate: ./login.sh (sudo twingate setup, poi twingate start)"
    return 0
}

vuole_connector() {
    info "Connector Twingate in Docker su questo PC: serve solo se nessun altro PC della stessa rete fa gia'"
    info "da connector. I token li incolli tu al passo degli accessi, nascosti; non finiscono in nessun file."
    chiedi_sn accesso.connector "Preparare il connector Twingate in Docker su questo PC?" N
}

installa_strumento() {  # $1 nome in strumenti/ → ~/.local/bin
    if [ "$(copia_se_diverso "$LINUX_SETUP_DIR/strumenti/$1" "$HOME/.local/bin/$1" 0755)" = cambiato ]; then
        ok "~/.local/bin/$1 installato"
    fi
}

# ---------- niente sospensione ----------
# il bus della sessione dell'utente, anche da ssh (gsettings e xfconf ci scrivono)
con_bus() {
    local bus
    bus="/run/user/$(id -u)/bus"
    if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "$bus" ]; then
        DBUS_SESSION_BUS_ADDRESS="unix:path=$bus" "$@"
    else
        "$@"
    fi
}

schema_esiste() { ha gsettings && gsettings list-schemas 2>/dev/null | grep -x "$1" >/dev/null; }

# Coperchio chiuso con l'alimentatore: logind lo ignora (a batteria sospende come sempre)
niente_sospensione_coperchio() {
    local f=/etc/systemd/logind.conf.d/90-lid-ac.conf
    printf '%s\n' "[Login]" "# Scritto da agents-linux-setup (sezione accesso-remoto): con l'alimentatore il coperchio chiuso" \
        "# non sospende, il PC resta raggiungibile. A batteria vale HandleLidSwitch (suspend)." \
        "HandleLidSwitchExternalPower=ignore" > "$STATO_DIR/lid"
    if [ -f "$f" ] && cmp -s "$STATO_DIR/lid" "$f"; then
        ok "Coperchio chiuso con l'alimentatore: nessuna sospensione (gia' configurato)"
        return 0
    fi
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo mkdir -p $(dirname "$f") && printf '[Login]\\nHandleLidSwitchExternalPower=ignore\\n' | sudo tee $f && sudo systemctl reload systemd-logind"
        return 0
    fi
    sudo install -d -m 0755 "$(dirname "$f")"
    sudo install -m 0644 "$STATO_DIR/lid" "$f"
    # rilegge la configurazione senza chiudere le sessioni
    sudo systemctl reload systemd-logind 2>/dev/null || sudo systemctl kill -s HUP systemd-logind
    ok "Coperchio chiuso con l'alimentatore: nessuna sospensione ($f)"
}

# Inattivita' con l'alimentatore: mai sospendere, in ogni desktop installato (solo dove c'e' lo schema)
niente_sospensione_desktop() {
    local s
    s=org.gnome.settings-daemon.plugins.power
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-inactive-ac-type 'nothing' || true
        ok "GNOME: nessuna sospensione per inattivita' con l'alimentatore"
    fi
    s=org.cinnamon.settings-daemon.plugins.power
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-inactive-ac-timeout 0 || true
        con_bus gsettings set "$s" lid-close-ac-action 'nothing' || true
        ok "Cinnamon: nessuna sospensione con l'alimentatore"
    fi
    s=org.mate.power-manager
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-computer-ac 0 || true
        con_bus gsettings set "$s" action-lid-ac 'nothing' || true
        ok "MATE: nessuna sospensione con l'alimentatore"
    fi
    if ha xfconf-query && ha xfce4-power-manager; then
        # xfce4-power-manager decide lui sul coperchio (se no vale logind): gli si lascia logind, che
        # con l'alimentatore ignora il coperchio; inattivita' 0 = mai
        con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/logind-handle-lid-switch -n -t bool -s true 2>/dev/null \
            || con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/logind-handle-lid-switch -s true 2>/dev/null || true
        con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-ac -n -t uint -s 0 2>/dev/null \
            || con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-ac -s 0 2>/dev/null || true
        ok "XFCE: nessuna sospensione per inattivita' con l'alimentatore"
    fi
    # La schermata di accesso di GNOME (gdm) sospende da sola dopo 20 minuti se nessuno entra: un PC
    # riavviato da remoto sparirebbe. Impostazione di sistema per l'utente gdm.
    if [ -f /etc/dconf/profile/gdm ] && ha dconf; then
        if [ "$SUDO_OK" = 1 ]; then
            printf '%s\n' "# Scritto da agents-linux-setup (sezione accesso-remoto)" "[org/gnome/settings-daemon/plugins/power]" \
                "sleep-inactive-ac-type='nothing'" > "$STATO_DIR/gdm-power"
            sudo install -d -m 0755 /etc/dconf/db/gdm.d
            if ! cmp -s "$STATO_DIR/gdm-power" /etc/dconf/db/gdm.d/90-agents-linux-setup-power; then
                sudo install -m 0644 "$STATO_DIR/gdm-power" /etc/dconf/db/gdm.d/90-agents-linux-setup-power
                sudo dconf update
            fi
            ok "Schermata di accesso (gdm): nessuna sospensione con l'alimentatore"
        fi
    fi
}

sezione_accesso_remoto() {
    local args=() connector=0 def_sosp=N
    ssh_server
    twingate_client
    if vuole_connector; then
        connector=1
        args+=(--docker-bip)
        # Docker sta nella sezione programmi: la funzione e' la stessa
        if ! ha docker; then
            # shellcheck source=08-programmi.sh
            . "$LINUX_SETUP_DIR/sezioni/08-programmi.sh"
            installa_docker
        fi
    fi
    [ "$RUOLO" = server ] && def_sosp=S
    info "Niente sospensione: con l'alimentatore il PC non si sospende (coperchio chiuso o inattivita');"
    info "a batteria resta tutto com'e'. Utile per un PC da raggiungere da remoto."
    if chiedi_sn accesso.niente-sospensione "Mai sospendere con l'alimentatore?" "$def_sosp"; then
        niente_sospensione_coperchio
        niente_sospensione_desktop
    fi
    info "Protezioni: sshd, rete, Docker e connector mai uccisi per memoria esaurita; riavvio da solo dopo"
    info "un crash del kernel (kernel.panic = 20)."
    if chiedi_sn accesso.protezioni "Attivare le protezioni dell'accesso remoto?" S; then
        if [ "$SUDO_OK" = 1 ]; then
            # esce con 1 se qualcosa non risulta protetto: lo dice lui, non ferma la sezione
            bash "$LINUX_SETUP_DIR/strumenti/protezioni-remoto.sh" ${args[@]+"${args[@]}"} \
                || avviso "Protezioni dell'accesso remoto: qualcosa da controllare (vedi sopra)."
        else
            per_admin "sudo bash $LINUX_SETUP_DIR/strumenti/protezioni-remoto.sh ${args[*]:-}   # (dal repository agents-linux-setup)"
        fi
    fi
    if [ "$connector" = 1 ] || docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        installa_strumento twingate-connector
        if ! docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
            da_fare "Crea il connector Twingate: ./login.sh (o twingate-connector crea; chiede rete e token)"
        fi
    fi
    if ha gnome-keyring-daemon; then
        installa_strumento sblocca-portachiavi
    fi
    if [ "$RUOLO" = pc ]; then
        info "Remmina: client per i desktop remoti (VNC e RDP), anche attraverso un tunnel ssh."
        if chiedi_sn accesso.remmina "Installare Remmina?" S; then
            installa_se_esistono remmina remmina-plugin-vnc remmina-plugin-rdp
        fi
    fi
    # i servizi dell'utente (tmux, desktop remoto, controllo del connector) partono all'avvio
    if [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != yes ]; then
        loginctl enable-linger "$USER" 2>/dev/null || { [ "$SUDO_OK" = 1 ] && sudo loginctl enable-linger "$USER"; } \
            || per_admin "sudo loginctl enable-linger $USER"
    fi
    annota "✅ accesso-remoto: ssh $(installato openssh-server && echo si || echo no)$([ -f "$SSHD_DROPIN" ] && echo ' (solo chiavi)'), Twingate $(ha twingate && echo si || echo no)$([ "$connector" = 1 ] && echo ', connector in Docker')"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_accesso_remoto "$@"
fi
