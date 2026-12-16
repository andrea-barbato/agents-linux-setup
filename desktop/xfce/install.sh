#!/bin/bash
# install.sh — pannello di XFCE "stile Ubuntu":
#   in basso le app fisse (launchers.txt + ~/.config/agents-pc-setup/launchers.txt, e il vecchio
#   lanciatori.txt se c'e') e la griglia delle applicazioni (lo spazio e' riservato: le finestre si
#   fermano sopra);
#   in alto le finestre aperte con il titolo, spazi di lavoro, notifiche, volume, batteria, orologio.
# Tema: GTK Yaru-bark-dark (o Yaru-dark), icone Adwaita, carattere Cantarell 11, finestre Yaru-dark,
# quando sono installati (pacchetti yaru-theme-gtk, adwaita-icon-theme, fonts-cantarell).
# Prima salva una copia di quello che sostituisce in ~/.config/xfce4/backup-pannello-<data>.
#
# Uso:  ./install.sh                  da un terminale della sessione XFCE: applica subito
#       ./install.sh --at-next-login  lo applica da solo al prossimo accesso a XFCE (una volta)
# I lanciatori sono copie dei file .desktop delle app di questo PC: un'app che manca non ha l'icona.

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XFCE_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/xfce4"
PANEL_XML="$XFCE_CONF/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/agents-pc-setup-pannello-xfce.desktop"
EXTRA="${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/launchers.txt"
# a PC set up before keeps it in ~/.config/agents-linux-setup until the setup moves that folder
[ -f "$EXTRA" ] || EXTRA="${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/launchers.txt"
# il nome che il file aveva prima: si legge anche quello, se c'e'
EXTRA_VECCHIO="$(dirname "$EXTRA")/lanciatori.txt"
DIRS_APP=("$HOME/.local/share/applications" "$HOME/.local/share/flatpak/exports/share/applications"
    /var/lib/flatpak/exports/share/applications /var/lib/snapd/desktop/applications
    /usr/local/share/applications /usr/share/applications)

uso() {
    if [ "$LINGUA" = it ]; then
        cat <<EOF
Uso: $0 [--at-next-login]
Pannello di XFCE "stile Ubuntu": in basso le app fisse (desktop/xfce/launchers.txt piu'
~/.config/agents-pc-setup/launchers.txt) e la griglia delle applicazioni; in alto le finestre
aperte, spazi di lavoro, notifiche, volume, batteria, orologio. Tema scuro (Yaru, Adwaita, Cantarell)
quando e' installato. Prima salva una copia di quello che sostituisce in
~/.config/xfce4/backup-pannello-<data>.
  (niente)          da un terminale della sessione XFCE: applica subito
  --at-next-login   lo applica da solo al prossimo accesso a XFCE (una volta)
EOF
    else
        cat <<EOF
Usage: $0 [--at-next-login]
Ubuntu-style XFCE panel: the pinned apps at the bottom (desktop/xfce/launchers.txt plus
~/.config/agents-pc-setup/launchers.txt) and the application grid; at the top the open windows,
workspaces, notifications, volume, battery, clock. Dark theme (Yaru, Adwaita, Cantarell) when it is
installed. It first saves a copy of what it replaces in ~/.config/xfce4/backup-pannello-<date>.
  (nothing)         from a terminal of the XFCE session: applies it now
  --at-next-login   applies it by itself at the next login to XFCE (once)
EOF
    fi
}

trova_desktop() {  # $1 nome o percorso: stampa il file trovato
    local d p="$1"
    if [[ "$p" == */* ]]; then
        p="${p/#\~/$HOME}"
        [ -f "$p" ] && { echo "$p"; return 0; }
        return 1
    fi
    for d in "${DIRS_APP[@]}"; do
        [ -f "$d/$p" ] && { echo "$d/$p"; return 0; }
    done
    return 1
}

imposta() {  # canale proprieta' tipo valore
    xfconf-query -c "$1" -p "$2" -s "$4" 2>/dev/null || xfconf-query -c "$1" -p "$2" -n -t "$3" -s "$4"
}

tema() {
    local t
    for t in Yaru-bark-dark Yaru-dark; do
        [ -d "/usr/share/themes/$t" ] && { imposta xsettings /Net/ThemeName string "$t"; break; }
    done
    [ -d /usr/share/icons/Adwaita ] && imposta xsettings /Net/IconThemeName string Adwaita
    [ -d /usr/share/icons/Adwaita ] && imposta xsettings /Gtk/CursorThemeName string Adwaita
    if fc-list 2>/dev/null | grep -i cantarell >/dev/null; then
        imposta xsettings /Gtk/FontName string "Cantarell 11"
        imposta xfwm4 /general/title_font string "Cantarell Bold 10"
    fi
    [ -d /usr/share/themes/Yaru-dark/xfwm4 ] && imposta xfwm4 /general/theme string Yaru-dark
    return 0
}

# scrive il pannello: lanciatori in ~/.config/xfce4/panel/launcher-N, configurazione in PANEL_XML
scrivi_pannello() {
    # launchers start at plugin-30: verify.sh recognises the panel by plugin-30, keep the number
    local riga c f n=30 ids="" plugins="" manca="" trovato candidati
    rm -rf "$XFCE_CONF/panel"/launcher-*
    mkdir -p "$XFCE_CONF/panel" "$(dirname "$PANEL_XML")"
    while IFS= read -r riga; do
        riga="${riga%%#*}"
        [ -n "${riga// /}" ] || continue
        trovato=""
        read -ra candidati <<< "$riga"
        for c in "${candidati[@]}"; do
            if f="$(trova_desktop "$c")"; then trovato="$f"; break; fi
        done
        if [ -z "$trovato" ]; then
            manca="$manca ${candidati[0]}"
            continue
        fi
        mkdir -p "$XFCE_CONF/panel/launcher-$n"
        cp "$trovato" "$XFCE_CONF/panel/launcher-$n/"
        ids="$ids        <value type=\"int\" value=\"$n\"/>
"
        plugins="$plugins    <property name=\"plugin-$n\" type=\"string\" value=\"launcher\">
      <property name=\"items\" type=\"array\">
        <value type=\"string\" value=\"$(basename "$trovato")\"/>
      </property>
    </property>
"
        n=$((n + 1))
    done < <(cat "$QUI/launchers.txt" "$EXTRA" "$EXTRA_VECCHIO" 2>/dev/null)
    cat > "$PANEL_XML" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!-- Scritto da agents-pc-setup/desktop/xfce/install.sh: rilancialo per aggiornarlo. -->
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <value type="int" value="2"/>
    <property name="dark-mode" type="bool" value="true"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="icon-size" type="uint" value="16"/>
      <property name="size" type="uint" value="30"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
        <value type="int" value="8"/>
        <value type="int" value="9"/>
        <value type="int" value="10"/>
        <value type="int" value="11"/>
        <value type="int" value="12"/>
        <value type="int" value="13"/>
        <value type="int" value="14"/>
      </property>
    </property>
    <property name="panel-2" type="empty">
      <property name="nrows" type="uint" value="1"/>
      <property name="position" type="string" value="p=8;x=0;y=0"/>
      <property name="mode" type="uint" value="0"/>
      <property name="length" type="uint" value="100"/>
      <property name="size" type="uint" value="48"/>
      <property name="icon-size" type="uint" value="32"/>
      <property name="autohide-behavior" type="uint" value="0"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="disable-struts" type="bool" value="false"/>
      <property name="plugin-ids" type="array">
${ids}        <value type="int" value="1"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="applicationsmenu">
      <property name="show-button-title" type="bool" value="false"/>
      <property name="button-icon" type="string" value="view-app-grid-symbolic"/>
    </property>
    <property name="plugin-2" type="string" value="tasklist">
      <property name="show-labels" type="bool" value="true"/>
      <property name="flat-buttons" type="bool" value="true"/>
      <property name="show-handle" type="bool" value="false"/>
      <property name="grouping" type="uint" value="0"/>
      <property name="middle-click" type="uint" value="1"/>
    </property>
    <property name="plugin-3" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-4" type="string" value="pager"/>
    <property name="plugin-5" type="string" value="separator">
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-6" type="string" value="systray">
      <property name="square-icons" type="bool" value="true"/>
    </property>
    <property name="plugin-8" type="string" value="pulseaudio">
      <property name="enable-keyboard-shortcuts" type="bool" value="true"/>
      <property name="show-notifications" type="bool" value="true"/>
    </property>
    <property name="plugin-9" type="string" value="power-manager-plugin"/>
    <property name="plugin-10" type="string" value="notification-plugin"/>
    <property name="plugin-11" type="string" value="separator">
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-12" type="string" value="clock"/>
    <property name="plugin-13" type="string" value="separator">
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-14" type="string" value="actions"/>
${plugins}  </property>
</channel>
EOF
    echo "$(t Launchers Lanciatori): $((n - 30))."
    [ -z "$manca" ] || echo "$(t "Apps not found on this PC (no icon)" "App non trovate su questo PC (nessuna icona)"):$manca"
}

applica() {
    local b
    command -v xfce4-panel >/dev/null 2>&1 || { echo "❌ $(t "XFCE is not installed." "XFCE non e' installato.")"; exit 1; }
    b="$XFCE_CONF/backup-pannello-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$b"
    cp -a "$XFCE_CONF/panel" "$b/" 2>/dev/null || true
    cp -a "$PANEL_XML" "$b/" 2>/dev/null || true
    echo "$(t "Copy of the previous configuration" "Copia della configurazione di prima"): $b"
    # il pannello va fermato insieme a xfconfd, altrimenti al riavvio rimette la sua copia in memoria
    xfce4-panel --quit 2>/dev/null || true
    pkill -u "$(id -u)" -x xfconfd 2>/dev/null || true
    sleep 1
    scrivi_pannello
    (setsid xfce4-panel >/dev/null 2>&1 &)
    sleep 2
    tema
    echo "✅ $(t "XFCE panel and theme applied." "Pannello e tema di XFCE applicati.")"
}

case "${1:-}" in
    "")
        if [ -z "${DISPLAY:-}" ] || [[ ":${XDG_CURRENT_DESKTOP:-}:" != *:XFCE:* ]]; then
            t "Run it from a terminal of the XFCE session (or: $0 --at-next-login)." "Lancialo da un terminale della sessione XFCE (oppure: $0 --at-next-login)."
            echo; exit 1
        fi
        applica
        ;;
    --at-next-login)
        mkdir -p "$(dirname "$AUTOSTART")"
        cat > "$AUTOSTART" <<EOF
[Desktop Entry]
Type=Application
Name=Ubuntu-style XFCE panel (once)
Name[it]=Pannello XFCE stile Ubuntu (una volta)
Comment=agents-pc-setup: applies panel and theme at the first login to XFCE, then removes itself
Comment[it]=agents-pc-setup: applica pannello e tema al primo accesso a XFCE, poi si toglie
Exec=$QUI/install.sh --from-autostart
OnlyShowIn=XFCE;
X-GNOME-Autostart-enabled=true
EOF
        echo "✅ $(t "Panel and theme will be applied at the next login to XFCE." "Pannello e tema verranno applicati al prossimo accesso a XFCE.")"
        ;;
    --from-autostart)
        # all'accesso il pannello parte insieme a questo: gli lascio qualche secondo
        sleep 5
        mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}"
        applica > "${XDG_CACHE_HOME:-$HOME/.cache}/agents-pc-setup-pannello.log" 2>&1 && rm -f "$AUTOSTART"
        ;;
    -h|--help) uso ;;
    *) uso >&2; exit 2 ;;
esac
