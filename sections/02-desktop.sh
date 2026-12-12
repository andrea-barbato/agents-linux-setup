#!/bin/bash
# 02-desktop.sh — (pc) XFCE, il desktop scelto: piu' leggero di GNOME, con il pannello "stile Ubuntu"
# (desktop/xfce/install.sh), tema scuro e ~/.xsessionrc che fa partire XFCE (e ogni sessione X11
# che non e' GNOME) anche dopo GNOME con il linger attivo.
# Su Xubuntu e Linux Mint Xfce XFCE c'e' gia': aggiunge solo quello che manca. Su un PC con GNOME,
# Cinnamon o MATE lo mette accanto: si sceglie alla schermata di accesso. Il gestore dell'accesso che
# c'e' (gdm3 o lightdm) resta; se non ce n'e' nessuno mette lightdm.
# Da sola: ./sections/02-desktop.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PACCHETTI_XFCE=(xfce4 xfce4-goodies xfce4-terminal thunar mousepad xfce4-power-manager xfce4-notifyd
    xfce4-pulseaudio-plugin network-manager-gnome)
PACCHETTI_TEMA=(yaru-theme-gtk yaru-theme-icon adwaita-icon-theme fonts-cantarell)

gestore_accesso() { basename "$(cat /etc/X11/default-display-manager 2>/dev/null || echo nessuno)"; }
# lo stesso, per i messaggi ("nessuno" nella lingua scelta)
nome_gestore_accesso() {
    local dm
    dm="$(gestore_accesso)"
    if [ "$dm" = nessuno ]; then t none nessuno; else echo "$dm"; fi
}

installa_xfce() {
    local dm
    if ha_xfce; then
        ok "XFCE already installed" "XFCE gia' installato"
        installa_se_esistono "${PACCHETTI_XFCE[@]}"
        return 0
    fi
    dm="$(gestore_accesso)"
    if [ "$SUDO_OK" = 1 ] && [ "$dm" != nessuno ]; then
        # il gestore dell'accesso che c'e' resta quello predefinito, anche se arriva lightdm
        printf '%s shared/default-x-display-manager select %s\n' gdm3 "$dm" lightdm "$dm" | sudo debconf-set-selections
    fi
    installa_se_esistono "${PACCHETTI_XFCE[@]}"
    if [ "$dm" = nessuno ]; then
        installa_pacchetti lightdm lightdm-gtk-greeter
    fi
    da_fare "Log out and back in choosing the Xfce session (gear or menu on the login screen)" \
            "Esci e rientra scegliendo la sessione Xfce (ingranaggio o menu nella schermata di accesso)"
}

# XFCE come sessione predefinita di questo utente (AccountsService, vale per gdm3 e lightdm)
sessione_predefinita() {
    local percorso attuale
    [ "$SUDO_OK" = 1 ] || return 0
    ha busctl || return 0
    percorso="/org/freedesktop/Accounts/User$(id -u)"
    attuale="$(busctl get-property org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User XSession 2>/dev/null | sed -E 's/^s "(.*)"$/\1/')"
    if [ "$attuale" = xfce ]; then
        ok "XFCE is already the default session of $USER" "XFCE e' gia' la sessione predefinita di $USER"
        return 0
    fi
    chiedi_sn desktop.predefinito "Make XFCE the default session of $USER?" "Rendere XFCE la sessione predefinita di $USER?" S || return 0
    if sudo busctl call org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User SetXSession s xfce; then
        sudo busctl call org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User SetSession s xfce 2>/dev/null || true
        ok "Default session: XFCE" "Sessione predefinita: XFCE"
    else
        avviso "Cannot set it: choose Xfce on the login screen (then it stays that way)." \
               "Non riesco a impostarla: scegli Xfce alla schermata di accesso (poi resta quella)."
    fi
}

xsessionrc() {
    blocco_file "$HOME/.xsessionrc" "agents-linux-setup xsessionrc" "$(cat "$LINUX_SETUP_DIR/desktop/xfce/xsessionrc")"
    ok "~/.xsessionrc: X11 sessions other than GNOME start even after GNOME (agents-linux-setup block)" \
       "~/.xsessionrc: le sessioni X11 diverse da GNOME partono anche dopo GNOME (blocco agents-linux-setup)"
}

pannello() {
    chiedi_sn desktop.pannello "Ubuntu-style XFCE panel (pinned apps at the bottom, windows at the top; a copy of the old one)?" \
        "Pannello di XFCE stile Ubuntu (app fisse in basso, finestre in alto; copia di quello di prima)?" S || return 0
    if in_sessione_xfce; then
        bash "$LINUX_SETUP_DIR/desktop/xfce/install.sh"
    else
        bash "$LINUX_SETUP_DIR/desktop/xfce/install.sh" --at-next-login
    fi
}

sezione_desktop() {
    local d dm
    if ! ha_xfce; then
        d="$(desktop_installati)"
        info "Installed desktops: $d. XFCE is added alongside: choose the session on the login screen." \
             "Desktop installati: $d. XFCE si aggiunge: alla schermata di accesso scegli la sessione."
        if ! chiedi_sn desktop.xfce "Install XFCE?" "Installare XFCE?" S; then
            info "XFCE not installed: skipping the rest of the section." "XFCE non installato: salto il resto della sezione."
            return 0
        fi
    fi
    installa_xfce
    installa_se_esistono "${PACCHETTI_TEMA[@]}"
    sessione_predefinita
    xsessionrc
    pannello
    d="$(desktop_installati)"
    dm="$(nome_gestore_accesso)"
    annota "✅ desktop: XFCE ($d), login manager $dm" "✅ desktop: XFCE ($d), gestore dell'accesso $dm"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_desktop "$@"
fi
