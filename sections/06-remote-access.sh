#!/bin/bash
# 06-remote-access.sh — raggiungere il PC da remoto e non perderlo:
#   - sshd con il solo accesso a chiave (niente password), se in ~/.ssh/authorized_keys c'e' una chiave;
#   - client Twingate dal repository ufficiale (lo colleghi poi con login.sh);
#   - a richiesta, Tailscale dal repository ufficiale (chiave controllata con l'impronta; login.sh tailscale):
#     alternativa a Twingate, comoda tra PC tuoi;
#   - at boot only what lets the others reach THIS PC (sshd, the Twingate connector and Docker, Tailscale if
#     this PC is to be reachable). The way OUT to the other PCs (Twingate client, Tailscale otherwise) starts
#     when needed: a Remote PCs icon turns it on (twingate start, tailscale up).
#   - protezioni (tools/remote-protections.sh): sshd, rete, Docker e connector mai uccisi per memoria
#     esaurita; riavvio da solo dopo un crash del kernel; a richiesta, niente sospensione con
#     l'alimentatore (coperchio e inattivita', per ogni desktop installato);
#   - a richiesta, il connector Twingate in Docker su questo PC: qui si prepara (Docker e il comando
#     twingate-connector), i token li incolli tu al passo degli accessi (login.sh), mai su una riga di comando;
#   - unlock-keyring, se c'e' gnome-keyring; sul pc Remmina, per i desktop remoti dei server, e le icone dei
#     PC remoti (tools/remote-pcs, con kitty ufficiale in ~/.local/kitty.app, whiptail e xclip).
# Da sola: ./sections/06-remote-access.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SSHD_DROPIN=/etc/ssh/sshd_config.d/05-agents-pc-setup.conf
# the same file with the old name of the project (PCs set up before): renamed at the next run
SSHD_DROPIN_VECCHIO=/etc/ssh/sshd_config.d/05-agents-linux-setup.conf
GDM_POWER=/etc/dconf/db/gdm.d/90-agents-pc-setup-power
GDM_POWER_VECCHIO=/etc/dconf/db/gdm.d/90-agents-linux-setup-power
# Tailscale: repository ufficiale (pkgs.tailscale.com) e impronta della sua chiave di firma
TAILSCALE_REPO=https://pkgs.tailscale.com/stable/ubuntu
TAILSCALE_IMPRONTA=2596A99EAAB33821893C0A79458CA832957F5868
# kitty ufficiale per le finestre dei PC remoti (https://github.com/kovidgoyal/kitty/releases): per cambiare
# versione aggiorna anche lo sha256 di kitty-<versione>-x86_64.txz. Quello di Ubuntu 22.04 (0.21) scarta
# le copie oltre ~6 KB ("OSC sequence too long").
KITTY_VER=0.49.2
KITTY_SHA256=d573618b911e9c461bd421b96c13c74c7f1cb2f1ac9c327818d4ff84366cf5c6
KITTY_APP="$HOME/.local/kitty.app"

# ---------- ssh ----------
chiavi_autorizzate() { [ -s "$HOME/.ssh/authorized_keys" ] && grep -qE '^(ssh-|ecdsa-|sk-)' "$HOME/.ssh/authorized_keys"; }

ssh_server() {
    local conf tmp servizio=ssh
    if ! installato openssh-server; then
        chiedi_sn accesso.ssh "Install the ssh server (openssh-server)?" "Installare il server ssh (openssh-server)?" S || return 0
        installa_pacchetti openssh-server
        installato openssh-server || return 0
    fi
    if [ "$SUDO_OK" = 1 ]; then
        systemctl is-enabled --quiet ssh.socket 2>/dev/null && servizio=ssh.socket
        systemctl is-enabled --quiet "$servizio" 2>/dev/null || sudo systemctl enable --now "$servizio"
    fi
    if ! chiavi_autorizzate; then
        info "There is no key in ~/.ssh/authorized_keys: for now the password login stays." \
             "In ~/.ssh/authorized_keys non c'e' nessuna chiave: per ora l'accesso con la password resta."
        da_fare "From your PC: ssh-copy-id $USER@$(hostname -s) (or the remote-pcs icon offers it), then ./setup.sh --section remote-access to turn passwords off" \
                "Dal tuo PC: ssh-copy-id $USER@$(hostname -s) (o lo propone l'icona di remote-pcs), poi ./setup.sh --section remote-access per togliere le password"
        return 0
    fi
    # Il primo valore letto vince: il file deve venire prima di 50-cloud-init.conf (che sui server
    # cloud riaccende le password). Le sessioni gia' aperte non cadono.
    if [ -f "$SSHD_DROPIN_VECCHIO" ]; then
        if [ "$SUDO_OK" = 1 ]; then sudo mv "$SSHD_DROPIN_VECCHIO" "$SSHD_DROPIN"; else per_admin "sudo mv $SSHD_DROPIN_VECCHIO $SSHD_DROPIN"; fi
    fi
    conf="# Scritto da agents-pc-setup (sezione remote-access): solo chiavi, niente password ne' root.
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no"
    if [ -f "$SSHD_DROPIN" ] && [ "$(cat "$SSHD_DROPIN")" = "$conf" ]; then
        ok "ssh: key login only (already configured)" "ssh: solo accesso a chiave (gia' configurato)"
        return 0
    fi
    chiedi_sn accesso.solo-chiavi "ssh: turn off the password login (only the key stays)?" \
        "ssh: togliere l'accesso con la password (resta solo la chiave)?" S || return 0
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "printf '%s\\n' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' | sudo tee $SSHD_DROPIN && sudo sshd -t && sudo systemctl reload ssh"
        return 0
    fi
    if ! grep -qsE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/\*\.conf' /etc/ssh/sshd_config; then
        avviso "/etc/ssh/sshd_config does not read sshd_config.d: not touching ssh (add PasswordAuthentication no by hand)." \
               "/etc/ssh/sshd_config non legge sshd_config.d: non tocco ssh (aggiungi a mano PasswordAuthentication no)."
        return 0
    fi
    tmp="$(mktemp)"
    printf '%s\n' "$conf" > "$tmp"
    sudo install -m 0644 "$tmp" "$SSHD_DROPIN"
    rm -f "$tmp"
    if ! sudo sshd -t; then
        sudo rm -f "$SSHD_DROPIN"
        avviso "Invalid ssh configuration: removed, ssh stays as it was." \
               "Configurazione di ssh non valida: tolta, ssh resta com'era."
        return 0
    fi
    systemctl is-active --quiet ssh && sudo systemctl reload ssh
    ok "ssh: key login only ($SSHD_DROPIN)" "ssh: solo accesso a chiave ($SSHD_DROPIN)"
}

# ---------- Twingate ----------
# The client is the way OUT, to the other PCs of the Twingate network: not at boot, a Remote PCs icon
# turns it on (twingate start) and the login, if needed, comes then. PCs set up before had it at boot.
twingate_su_richiesta() {
    ha twingate || return 0
    [ "$(cat /etc/twingate/autostart.conf 2>/dev/null)" = 1 ] || return 0
    if [ "$SUDO_OK" = 1 ]; then
        sudo twingate config autostart false >/dev/null 2>&1 || true
        ok "Twingate client: no longer at boot, it connects when you open a remote PC" \
           "Client Twingate: non piu' all'avvio, si collega quando apri un PC remoto"
    else
        per_admin "sudo twingate config autostart false   # Twingate client only when needed (agents-pc-setup)"
    fi
}

twingate_client() {
    if ha twingate; then
        ok "Twingate client already installed" "Client Twingate gia' installato"
        twingate_su_richiesta
        return 0
    fi
    info "Twingate client: to reach the other PCs of your Twingate network (and be reached as a client)." \
         "Client Twingate: serve per raggiungere gli altri PC della tua rete Twingate (e farsi raggiungere"
    info "The connector, the way in to this PC, is a separate question." \
         "come client). Il connector, cioe' la porta d'ingresso verso questo PC, e' una domanda a parte."
    chiedi_sn accesso.twingate "Install the Twingate client?" "Installare il client Twingate?" N || return 0
    # Il repository dello script ufficiale (binaries.twingate.com/client/linux/install.sh), ma con la
    # chiave in /etc/apt/keyrings e senza eseguire script scaricati come root.
    aggiungi_repo twingate https://packages.twingate.com/apt/gpg.key https://packages.twingate.com/apt/ "*" "*"
    installa_pacchetti twingate
    twingate_su_richiesta
    ha twingate && da_fare "Connect Twingate: ./login.sh twingate (sudo twingate setup, then twingate start)" \
                           "Collega Twingate: ./login.sh twingate (sudo twingate setup, poi twingate start)"
    return 0
}

vuole_connector() {
    info "Twingate connector in Docker on this PC: only needed if no other PC of the same network is a connector already." \
         "Connector Twingate in Docker su questo PC: serve solo se nessun altro PC della stessa rete fa gia'"
    info "You paste the tokens yourself at the login step, hidden; they end up in no file." \
         "da connector. I token li incolli tu al passo degli accessi, nascosti; non finiscono in nessun file."
    chiedi_sn accesso.connector "Prepare the Twingate connector in Docker on this PC?" \
        "Preparare il connector Twingate in Docker su questo PC?" N
}

# ---------- Tailscale ----------
# Tailscale is both ways at once: on, this PC is reachable and reaches the others. On the server it stays
# on at boot; on a pc it is asked (default no): then a unit turns it off at boot, a Remote PCs icon turns
# it on (tailscale up, no sudo thanks to --operator) and the login stays.
TAILSCALE_GIU=/etc/systemd/system/tailscale-down-at-boot.service
tailscale_avvio() {
    local def=N unit
    ha tailscale || return 0
    [ "$RUOLO" = server ] && def=S
    if profilo_remoto && chiedi_sn accesso.tailscale-raggiungibile "Tailscale on at boot, so the others can reach this PC?" \
        "Tailscale acceso all'avvio, cosi' gli altri raggiungono questo PC?" "$def"; then
        if [ -f "$TAILSCALE_GIU" ]; then
            if [ "$SUDO_OK" = 1 ]; then
                sudo systemctl disable --now tailscale-down-at-boot.service >/dev/null 2>&1 || true
                sudo rm -f "$TAILSCALE_GIU"
                sudo systemctl daemon-reload
            else
                per_admin "sudo systemctl disable tailscale-down-at-boot.service && sudo rm $TAILSCALE_GIU"
            fi
        fi
        ok "Tailscale: on at boot (this PC reachable)" "Tailscale: acceso all'avvio (PC raggiungibile)"
        return 0
    fi
    unit="[Unit]
Description=Tailscale off at boot: a Remote PCs icon turns it on (agents-pc-setup)
After=tailscaled.service
Requires=tailscaled.service

[Service]
Type=oneshot
# tailscaled may still be starting: a few tries
ExecStart=/bin/sh -c 'for i in 1 2 3 4 5 6 7 8 9 10; do $(command -v tailscale) down && exit 0; sleep 2; done; exit 0'

[Install]
WantedBy=multi-user.target"
    if [ "$SUDO_OK" != 1 ]; then
        per_admin "sudo systemctl enable tailscale-down-at-boot.service   # $(t "after writing it: see sections/06-remote-access.sh" "dopo averlo scritto: vedi sections/06-remote-access.sh")"
        return 0
    fi
    if [ "$(cat "$TAILSCALE_GIU" 2>/dev/null)" != "$unit" ]; then
        printf '%s\n' "$unit" | sudo tee "$TAILSCALE_GIU" >/dev/null
        sudo systemctl daemon-reload
    fi
    sudo systemctl enable tailscale-down-at-boot.service >/dev/null 2>&1
    ok "Tailscale: off at boot, it turns on when you open a remote PC" \
       "Tailscale: spento all'avvio, si accende quando apri un PC remoto"
}

tailscale_client() {
    local suite
    if ha tailscale; then
        ok "Tailscale already installed" "Tailscale gia' installato"
        tailscale_avvio
        return 0
    fi
    # remoto only: Tailscale only if it is the way in (asked in strada_per_entrare)
    profilo_postazione || [ "$(scelta accesso.tailscale)" = si ] || return 0
    info "Tailscale: another private network, an alternative to Twingate, handy between your own PCs: install it" \
         "Tailscale: un'altra rete privata, alternativa a Twingate, comoda tra PC tuoi: lo installi su tutti e"
    info "on both, log in, and they find each other by name. It opens no port on the router." \
         "due, fai l'accesso e si trovano per nome. Non apre porte sul router."
    chiedi_sn accesso.tailscale "Install Tailscale?" "Installare Tailscale?" N || return 0
    if ! suite="$(prima_suite_disponibile "$TAILSCALE_REPO" "$BASE_CODENAME" resolute noble jammy)"; then
        avviso "The Tailscale repository does not answer: Tailscale not installed (try again later)." \
               "Il repository di Tailscale non risponde: Tailscale non installato (riprova piu' tardi)."
        return 0
    fi
    aggiungi_repo tailscale "$TAILSCALE_REPO/$suite.noarmor.gpg" "$TAILSCALE_REPO" "$suite" main "" "$TAILSCALE_IMPRONTA"
    installa_pacchetti tailscale
    tailscale_avvio
    ha tailscale && da_fare "Connect Tailscale: ./login.sh tailscale (login in the browser)" \
                            "Collega Tailscale: ./login.sh tailscale (accesso nel browser)"
    return 0
}

installa_strumento() {  # $1 nome in tools/ → ~/.local/bin
    if [ "$(copia_se_diverso "$LINUX_SETUP_DIR/tools/$1" "$HOME/.local/bin/$1" 0755)" = cambiato ]; then
        ok "~/.local/bin/$1 installed" "~/.local/bin/$1 installato"
    fi
}

# ---------- icone dei PC remoti ----------
# kitty ufficiale in ~/.local/kitty.app, se non c'e' gia' quella versione (solo PC x86_64)
installa_kitty() {
    local tmp
    [ "$("$KITTY_APP/bin/kitty" --version 2>/dev/null | cut -d' ' -f2)" = "$KITTY_VER" ] && return 0
    [ "$(uname -m)" = x86_64 ] || return 1
    passo "kitty $KITTY_VER $(t "official, in" "ufficiale, in") $KITTY_APP"
    tmp="$(mktemp -d)"
    if curl -fsSL --proto '=https' -o "$tmp/kitty.txz" \
            "https://github.com/kovidgoyal/kitty/releases/download/v$KITTY_VER/kitty-$KITTY_VER-x86_64.txz" \
        && echo "$KITTY_SHA256  $tmp/kitty.txz" | sha256sum -c --quiet \
        && mkdir "$tmp/app" && tar -xJf "$tmp/kitty.txz" -C "$tmp/app"; then
        rm -rf "$KITTY_APP.vecchio"
        # le finestre aperte usano ancora quello di prima
        [ ! -d "$KITTY_APP" ] || mv "$KITTY_APP" "$KITTY_APP.vecchio"
        mv "$tmp/app" "$KITTY_APP"
        rm -rf "$tmp"
    else
        rm -rf "$tmp"
        return 1
    fi
}

pc_remoti() {
    info "Remote PCs: icons that open a terminal already connected to another PC (in its tmux), with its ports" \
         "PC remoti: icone che aprono un terminale gia' collegato a un altro PC (nel suo tmux), con le sue porte"
    info "here chosen from a menu. You add the PCs from the \"Remote PCs\" icon (guide: docs/remote-pcs.en.md)." \
         "qui scelte da un menu. I PC si aggiungono dall'icona \"PC remoti\" (guida: docs/remote-pcs.md)."
    chiedi_sn accesso.remote-pcs "Install the remote PC icons (remote-pcs)?" "Installare le icone dei PC remoti (remote-pcs)?" S || return 0
    installa_se_esistono whiptail xclip openssh-client
    if installa_kitty; then
        ok "kitty $KITTY_VER ($KITTY_APP)"
    elif ha kitty; then
        avviso "kitty $KITTY_VER not downloaded: the windows use the system kitty ($(kitty --version | cut -d' ' -f2))." \
               "kitty $KITTY_VER non scaricato: le finestre usano il kitty di sistema ($(kitty --version | cut -d' ' -f2))."
    else
        installa_se_esistono kitty
        ha kitty || avviso "No kitty: the windows use the desktop terminal, and the mouse copy stays on the remote PC." \
                           "Niente kitty: le finestre usano il terminale del desktop e la copia col mouse resta sul PC remoto."
    fi
    installa_strumento remote-pcs
    "$HOME/.local/bin/remote-pcs" refresh >/dev/null || avviso "remote-pcs refresh failed." "remote-pcs refresh non riuscito."
    ok "Remote PCs: \"Remote PCs\" icon in the applications menu (remote-pcs add to add a PC from the terminal)" \
       "PC remoti: icona \"PC remoti\" nel menu delle applicazioni (remote-pcs add per aggiungere un PC dal terminale)"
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
    printf '%s\n' "[Login]" "# Scritto da agents-pc-setup (sezione remote-access): con l'alimentatore il coperchio chiuso" \
        "# non sospende, il PC resta raggiungibile. A batteria vale HandleLidSwitch (suspend)." \
        "HandleLidSwitchExternalPower=ignore" > "$STATO_DIR/lid"
    if [ -f "$f" ] && cmp -s "$STATO_DIR/lid" "$f"; then
        ok "Lid closed on mains power: no sleep (already configured)" \
           "Coperchio chiuso con l'alimentatore: nessuna sospensione (gia' configurato)"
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
    ok "Lid closed on mains power: no sleep ($f)" "Coperchio chiuso con l'alimentatore: nessuna sospensione ($f)"
}

# Inattivita' con l'alimentatore: mai sospendere, in ogni desktop installato (solo dove c'e' lo schema)
niente_sospensione_desktop() {
    local s
    s=org.gnome.settings-daemon.plugins.power
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-inactive-ac-type 'nothing' || true
        ok "GNOME: no sleep when idle on mains power" "GNOME: nessuna sospensione per inattivita' con l'alimentatore"
    fi
    s=org.cinnamon.settings-daemon.plugins.power
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-inactive-ac-timeout 0 || true
        con_bus gsettings set "$s" lid-close-ac-action 'nothing' || true
        ok "Cinnamon: no sleep on mains power" "Cinnamon: nessuna sospensione con l'alimentatore"
    fi
    s=org.mate.power-manager
    if schema_esiste "$s"; then
        con_bus gsettings set "$s" sleep-computer-ac 0 || true
        con_bus gsettings set "$s" action-lid-ac 'nothing' || true
        ok "MATE: no sleep on mains power" "MATE: nessuna sospensione con l'alimentatore"
    fi
    if ha xfconf-query && ha xfce4-power-manager; then
        # xfce4-power-manager decide lui sul coperchio (se no vale logind): gli si lascia logind, che
        # con l'alimentatore ignora il coperchio; inattivita' 0 = mai
        con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/logind-handle-lid-switch -n -t bool -s true 2>/dev/null \
            || con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/logind-handle-lid-switch -s true 2>/dev/null || true
        con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-ac -n -t uint -s 0 2>/dev/null \
            || con_bus xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-ac -s 0 2>/dev/null || true
        ok "XFCE: no sleep when idle on mains power" "XFCE: nessuna sospensione per inattivita' con l'alimentatore"
    fi
    # La schermata di accesso di GNOME (gdm) sospende da sola dopo 20 minuti se nessuno entra: un PC
    # riavviato da remoto sparirebbe. Impostazione di sistema per l'utente gdm.
    if [ -f /etc/dconf/profile/gdm ] && ha dconf; then
        if [ "$SUDO_OK" = 1 ]; then
            printf '%s\n' "# Scritto da agents-pc-setup (sezione remote-access)" "[org/gnome/settings-daemon/plugins/power]" \
                "sleep-inactive-ac-type='nothing'" > "$STATO_DIR/gdm-power"
            sudo install -d -m 0755 /etc/dconf/db/gdm.d
            if ! cmp -s "$STATO_DIR/gdm-power" "$GDM_POWER" || [ -f "$GDM_POWER_VECCHIO" ]; then
                sudo install -m 0644 "$STATO_DIR/gdm-power" "$GDM_POWER"
                sudo rm -f "$GDM_POWER_VECCHIO"
                sudo dconf update
            fi
            ok "Login screen (gdm): no sleep on mains power" "Schermata di accesso (gdm): nessuna sospensione con l'alimentatore"
        fi
    fi
}

# ---------- profilo remoto: come arrivano gli altri PC a questo ----------
# The router's VPN (e.g. WireGuard on a FRITZ!Box) needs nothing here but ssh and a fixed address;
# Twingate needs the connector on this PC (or on another one of the same network); Tailscale stays on.
strada_per_entrare() {
    local def=router ip
    # a PC set up before: what it had then
    [ "$(scelta accesso.connector)" = si ] && def=twingate
    [ "$(scelta accesso.tailscale-raggiungibile)" = si ] && def=tailscale
    info "Way in: router = the VPN of the home router (e.g. WireGuard on a FRITZ!Box), nothing to install;" \
         "Strada per entrare: router = la VPN del router di casa (per esempio WireGuard sul FRITZ!Box), niente da installare;"
    info "twingate = connector in Docker on this PC; tailscale = Tailscale on at boot." \
         "twingate = connector in Docker su questo PC; tailscale = Tailscale acceso all'avvio."
    chiedi_tra accesso.via "How do the other PCs reach this one?" "Come arrivano a questo PC gli altri?" "$def" router twingate tailscale nessuna
    case "$RISPOSTA" in
        router)
            ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
            ok "Router VPN: reserve the address ${ip:-?} for this PC in the router" "VPN del router: nel router prenota l'indirizzo ${ip:-?} per questo PC"
            da_fare "Router: always give ${ip:-?} to $(hostname -s) (FRITZ!Box: Home Network > Network > edit the device > always assign this IPv4 address)" \
                    "Router: dai sempre ${ip:-?} a $(hostname -s) (FRITZ!Box: Rete domestica > Rete > modifica il dispositivo > assegna sempre lo stesso indirizzo IPv4)" ;;
        # the answer here is the more recent intent: it overrides an older "no" to the connector
        twingate)
            salva_scelta accesso.connector si ;;
        tailscale)
            salva_scelta accesso.tailscale si
            salva_scelta accesso.tailscale-raggiungibile si ;;
    esac
    # another way in: no connector to prepare (an existing one is not removed)
    case "$RISPOSTA" in router|nessuna) [ "$(scelta accesso.connector)" != si ] || salva_scelta accesso.connector no ;; esac
}

# ---------- profilo postazione: entrare negli altri PC ----------
postazione_chiave_e_vpn() {
    if ! ls "$HOME"/.ssh/id_* >/dev/null 2>&1; then
        da_fare "ssh key of this PC, to get into the other PCs: ./login.sh ssh" \
                "Chiave ssh di questo PC, per entrare negli altri PC: ./login.sh ssh"
    fi
    info "WireGuard (e.g. the VPN of a FRITZ!Box): NetworkManager has it already. Import the file the router gives you:" \
         "WireGuard (per esempio la VPN del FRITZ!Box): NetworkManager ce l'ha gia'. Importa il file che ti da' il router:"
    info "nmcli connection import type wireguard file <file>.conf — remote-pcs turns it on when you open a PC (--via wireguard)." \
         "nmcli connection import type wireguard file <file>.conf — remote-pcs la accende quando apri un PC (--via wireguard)."
}

sezione_remote_access() {
    local args=() connector=0 def_sosp
    if profilo_remoto; then
        ssh_server
        strada_per_entrare
    fi
    # the way out to the other PCs: postazione (or a client already there, to keep it on demand)
    if profilo_postazione || ha twingate; then twingate_client; fi
    tailscale_client
    profilo_postazione && postazione_chiave_e_vpn
    if profilo_remoto && vuole_connector; then
        connector=1
        args+=(--docker-bip)
        # Docker sta nella sezione programs: la funzione e' la stessa
        if ! ha docker; then
            # shellcheck source=08-programs.sh
            . "$LINUX_SETUP_DIR/sections/08-programs.sh"
            installa_docker
        fi
    fi
    if profilo_remoto; then
        # remoto: a PC to reach stays awake on mains power
        def_sosp=S
        info "No sleep: on mains power the PC does not go to sleep (lid closed or idle); on battery everything" \
             "Niente sospensione: con l'alimentatore il PC non si sospende (coperchio chiuso o inattivita');"
        info "stays as it is. Useful for a PC to reach remotely." \
             "a batteria resta tutto com'e'. Utile per un PC da raggiungere da remoto."
        if chiedi_sn accesso.niente-sospensione "Never sleep on mains power?" "Mai sospendere con l'alimentatore?" "$def_sosp"; then
            niente_sospensione_coperchio
            niente_sospensione_desktop
        fi
        info "Protections: sshd, network, Docker and connector never killed when memory runs out; reboot by itself" \
             "Protezioni: sshd, rete, Docker e connector mai uccisi per memoria esaurita; riavvio da solo dopo"
        info "after a kernel crash (kernel.panic = 20)." "un crash del kernel (kernel.panic = 20)."
        if chiedi_sn accesso.protezioni "Turn on the remote access protections?" "Attivare le protezioni dell'accesso remoto?" S; then
            if [ "$SUDO_OK" = 1 ]; then
                # esce con 1 se qualcosa non risulta protetto: lo dice lui, non ferma la sezione
                bash "$LINUX_SETUP_DIR/tools/remote-protections.sh" ${args[@]+"${args[@]}"} \
                    || avviso "Remote access protections: something to check (see above)." \
                              "Protezioni dell'accesso remoto: qualcosa da controllare (vedi sopra)."
            else
                per_admin "sudo bash $LINUX_SETUP_DIR/tools/remote-protections.sh ${args[*]:-}   # (agents-pc-setup)"
            fi
        fi
    fi
    if [ "$connector" = 1 ] || docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        installa_strumento twingate-connector
        # the connector is the way IN to this PC: Docker must start at boot (it may have been made on demand)
        if ! systemctl is-enabled --quiet docker.service 2>/dev/null; then
            if [ "$SUDO_OK" = 1 ]; then
                sudo systemctl enable docker.service containerd.service >/dev/null 2>&1 || true
                ok "Docker at boot, for the Twingate connector" "Docker all'avvio, per il connector Twingate"
            else
                per_admin "sudo systemctl enable docker.service containerd.service   # Twingate connector at boot"
            fi
        fi
        if ! docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
            da_fare "Create the Twingate connector: ./login.sh twingate (or twingate-connector create; it asks network and tokens)" \
                    "Crea il connector Twingate: ./login.sh twingate (o twingate-connector create; chiede rete e token)"
        fi
    fi
    if ha gnome-keyring-daemon; then
        installa_strumento unlock-keyring
    fi
    if [ "$RUOLO" = pc ] && profilo_postazione; then
        info "Remmina: client for remote desktops (VNC and RDP), also through an ssh tunnel." \
             "Remmina: client per i desktop remoti (VNC e RDP), anche attraverso un tunnel ssh."
        if chiedi_sn accesso.remmina "Install Remmina?" "Installare Remmina?" N; then
            installa_se_esistono remmina remmina-plugin-vnc remmina-plugin-rdp
        fi
        pc_remoti
    fi
    # i servizi dell'utente (tmux, desktop remoto, controllo del connector) partono all'avvio
    if [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != yes ]; then
        loginctl enable-linger "$USER" 2>/dev/null || { [ "$SUDO_OK" = 1 ] && sudo loginctl enable-linger "$USER"; } \
            || per_admin "sudo loginctl enable-linger $USER"
    fi
    annota "✅ remote-access: ssh $(si_no "$(installato openssh-server && echo 1)")$([ -f "$SSHD_DROPIN" ] && t ' (keys only)' ' (solo chiavi)'), Twingate $(si_no "$(ha twingate && echo 1)")$([ "$connector" = 1 ] && t ', connector in Docker' ', connector in Docker'), Tailscale $(si_no "$(ha tailscale && echo 1)")$([ -x "$HOME/.local/bin/remote-pcs" ] && echo ', remote-pcs')"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_remote_access "$@"
fi
