#!/bin/bash
# verifica.sh — controlla, sezione per sezione, che questo PC sia come lo lascia setup.sh. Solo lettura:
# niente sudo, nessuna modifica. ✅ a posto, ⚠️ da guardare, ❌ manca; ℹ️ = scelta non fatta o facoltativa.
# Le sezioni che hai saltato (scelte in ~/.config/agents-linux-setup/scelte) sono solo segnalate.
#
# Uso:  ./verifica.sh              tutto
#       ./verifica.sh NOME...      solo quelle sezioni (base desktop browser terminale protezioni
#                                  accesso-remoto agenti programmi desktop-remoto accessi)

# Niente -e: un controllo che non passa deve dare ❌, non fermare la verifica.
# v_ok, v_warn e v_ko tornano sempre 0, quindi "prova && v_ok ... || v_ko ..." e' un if/else.
# shellcheck disable=SC2015
set -uo pipefail

QUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/comune.sh
. "$QUI/lib/comune.sh"

N_OK=0 N_AVVISI=0 N_KO=0
v_ok()   { echo "✅ $*"; N_OK=$((N_OK + 1)); }
v_warn() { echo "⚠️ $*"; N_AVVISI=$((N_AVVISI + 1)); }
v_ko()   { echo "❌ $*"; N_KO=$((N_KO + 1)); }
v_info() { echo "ℹ️  $*"; }

# strumento COMANDO ETICHETTA COMANDO_VERSIONE... — ✅ con la versione o ❌
strumento() {
    local bin="$1" etichetta="$2" v
    shift 2
    if ha "$bin"; then
        v="$("$@" 2>/dev/null | head -n 1)"
        v_ok "$etichetta: ${v:-installato}"
    else
        v_ko "$etichetta: non trovato"
    fi
}

# la sezione e' stata scelta? (vuoto = mai chiesto)
scelta_sezione() { scelta "sezione.$1"; }

intestazione() {  # $1 nome sezione, $2 ruoli
    local s
    titolo "$1"
    if [ -n "$RUOLO" ] && [[ " $2 " != *" $RUOLO "* ]]; then
        v_info "sezione per il ruolo $2: qui il ruolo e' $RUOLO"
        return 1
    fi
    s="$(scelta_sezione "$1")"
    if [ "$s" = no ]; then
        v_info "sezione saltata nel setup (./setup.sh --sezione $1 per farla)"
        return 1
    fi
    return 0
}

linger_attivo() { [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = yes ]; }
in_bashrc() { grep -qF "# >>> $1 >>>" "$HOME/.bashrc" 2>/dev/null; }

# ---------- sezioni ----------
v_sistema() {
    titolo "Sistema"
    echo "   $DISTRO_NOME — base Ubuntu $BASE_VERSIONE ($BASE_CODENAME), $ARCH, kernel $(uname -r)"
    echo "   Ruolo: ${RUOLO:-non scelto} — desktop installati: $(desktop_installati) — sessione: ${XDG_CURRENT_DESKTOP:-nessuna}"
    if riavvio_richiesto; then
        v_warn "Riavvio richiesto da: $(sort -u /var/run/reboot-required.pkgs 2>/dev/null | paste -sd' ' || echo 'aggiornamenti')"
    else
        v_ok "Nessun riavvio in sospeso"
    fi
    case ":$PATH:" in *":$HOME/.local/bin:"*) v_ok "~/.local/bin nel PATH" ;; *) v_ko "~/.local/bin non e' nel PATH" ;; esac
}

v_base() {
    local c mancano=()
    intestazione base "pc server" || return 0
    for c in git curl wget jq rsync zip unzip tree make gcc tmux btop ssh python3; do
        ha "$c" || mancano+=("$c")
    done
    if [ ${#mancano[@]} -eq 0 ]; then
        v_ok "strumenti di base (git, curl, jq, rsync, build-essential, tmux, btop, ...)"
    else
        v_ko "mancano: ${mancano[*]}"
    fi
    strumento gh "GitHub CLI" gh --version
    if repo_configurato https://cli.github.com/packages; then
        v_ok "gh dal repository ufficiale di GitHub"
    elif [ "$(command -v gh 2>/dev/null)" = "$HOME/.local/bin/gh" ]; then
        v_ok "gh nella home (~/.local/bin, senza sudo)"
    else
        v_warn "gh non arriva dal repository di GitHub (quello di Ubuntu e' vecchio)"
    fi
    if [ "$BASE_LTS" = 1 ] && esiste_pacchetto "linux-generic-hwe-$BASE_VERSIONE"; then
        if installato "linux-generic-hwe-$BASE_VERSIONE"; then v_ok "kernel HWE installato"; else v_info "kernel HWE non installato (facoltativo)"; fi
    fi
}

v_desktop() {
    local xml="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
    intestazione desktop "pc" || return 0
    if ha_xfce; then
        v_ok "XFCE installato"
    elif [ "$(scelta desktop.xfce)" = no ]; then
        v_info "XFCE non scelto: il resto della sezione non serve"
        return 0
    else
        v_ko "XFCE non installato"
    fi
    if grep -qF "# >>> agents-linux-setup xsessionrc >>>" "$HOME/.xsessionrc" 2>/dev/null; then
        v_ok "~/.xsessionrc: sessioni X11 pulite dopo GNOME"
    else
        v_warn "~/.xsessionrc senza il blocco di agents-linux-setup"
    fi
    if grep -qs 'agents-linux-setup/desktop/xfce/installa.sh' "$xml"; then
        v_ok "pannello XFCE di agents-linux-setup"
    elif [ -f "$HOME/.config/autostart/agents-linux-setup-pannello-xfce.desktop" ]; then
        v_info "pannello XFCE: si applica al prossimo accesso a XFCE"
    elif [ "$(scelta desktop.pannello)" = no ]; then
        v_info "pannello XFCE: scelto di non cambiarlo"
    else
        v_warn "pannello XFCE non applicato (desktop/xfce/installa.sh da una sessione XFCE)"
    fi
}

v_browser() {
    intestazione browser "pc" || return 0
    if [ "$ARCH" = amd64 ]; then strumento google-chrome "Google Chrome" google-chrome --version; fi
    if LC_ALL=C apt-cache policy firefox 2>/dev/null | grep -A1 '^\s*\*\*\*' | grep packages.mozilla.org >/dev/null; then
        v_ok "Firefox dal repository di Mozilla: $(firefox --version 2>/dev/null)"
    elif ha snap && snap list firefox >/dev/null 2>&1; then
        if [ "$(scelta browser.firefox)" = snap ]; then v_ok "Firefox snap (scelto)"; else v_warn "Firefox e' lo snap"; fi
    elif installato firefox; then
        v_ok "Firefox .deb: $(dpkg-query -W -f='${Version}' firefox)"
    else
        v_ko "Firefox non installato"
    fi
}

v_terminale() {
    local sess="${TMUX_SESSION:-ufficio}" p
    intestazione terminale "pc server" || return 0
    strumento tmux tmux tmux -V
    if grep -qs 'Scritto da agents-linux-setup/strumenti/tmux.sh' "$HOME/.tmux.conf"; then v_ok "~/.tmux.conf di agents-linux-setup"; else v_ko "~/.tmux.conf non e' quello di agents-linux-setup"; fi
    for p in tpm tmux-resurrect tmux-continuum; do
        [ -d "$HOME/.tmux/plugins/$p" ] || v_ko "manca il plugin $p"
    done
    [ -x "$HOME/.local/bin/tmux-copy-clipboard" ] && v_ok "copia negli appunti (tmux-copy-clipboard)" || v_ko "manca ~/.local/bin/tmux-copy-clipboard"
    if [ "$(scelta terminale.autostart)" = no ]; then
        v_info "avvii automatici di tmux non scelti"
        return 0
    fi
    in_bashrc "tmux autostart" && v_ok "ogni terminale apre la sessione $sess" || v_warn "nessun avvio di tmux nel ~/.bashrc"
    if systemctl --user is-enabled --quiet "tmux-$sess.service" 2>/dev/null; then
        v_ok "tmux-$sess.service abilitato ($(systemctl --user is-active "tmux-$sess.service" 2>/dev/null))"
    else
        v_warn "tmux-$sess.service non abilitato"
    fi
    linger_attivo && v_ok "linger attivo: i servizi dell'utente partono all'accensione" || v_warn "linger non attivo"
    if systemctl is-enabled --quiet "tmux-save-at-shutdown-$USER.service" 2>/dev/null; then
        v_ok "salvataggio della griglia allo spegnimento"
    else
        v_info "niente salvataggio allo spegnimento (serve sudo): resta quello ogni 15 minuti"
    fi
}

v_protezioni() {
    local s="$HOME/.claude/settings.json" d
    intestazione protezioni "pc server" || return 0
    if swapon --show=NAME --noheadings 2>/dev/null | grep '^/dev/zram0$' >/dev/null; then v_ok "zram attiva"; else v_ko "zram non attiva"; fi
    if systemctl is-active --quiet earlyoom 2>/dev/null; then
        v_ok "earlyoom attivo ($(grep -oE -- '--prefer [^ ]+' /etc/default/earlyoom 2>/dev/null | head -1 | cut -c1-40)...)"
    else
        v_ko "earlyoom non attivo"
    fi
    [ -f /etc/sysctl.d/90-memory-pressure.conf ] && v_ok "sysctl della memoria (swappiness $(sysctl -n vm.swappiness))" || v_warn "sysctl della memoria non configurati"
    if [ -f "$s" ] && jq -e '.env.CLAUDE_CODE_TOOL_MEMORY_LIMIT' "$s" >/dev/null 2>&1; then
        v_ok "Claude Code: tetto per sessione $(jq -r '.env.CLAUDE_CODE_TOOL_MEMORY_LIMIT' "$s")"
    elif [ "$(scelta protezioni.agenti)" = no ]; then
        v_info "difese di memoria per gli agent non scelte"
    else
        v_ko "Claude Code: nessun tetto di memoria per sessione"
    fi
    if [ -f "$s" ] && jq -e --arg h "$HOME/.claude/hooks/memguard.sh" '[.hooks.PreToolUse[]?.hooks[]? | select(.command == $h)] | length > 0' "$s" >/dev/null 2>&1; then
        v_ok "hook memguard registrato"
    elif [ "$(scelta protezioni.agenti)" != no ]; then
        v_ko "hook memguard non registrato"
    fi
    if [ -f "$HOME/.claude/hooks/private-dirs.py" ]; then
        v_ok "cartelle private: $(sed 's/#.*//; /^[[:space:]]*$/d' "$HOME/.claude/private-dirs.txt" 2>/dev/null | wc -l) nell'elenco"
    else
        v_info "cartelle private non attive (facoltative)"
    fi
    for d in /sys/bus/pci/devices/*; do
        if [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] && [[ "$(cat "$d/class" 2>/dev/null)" == 0x03* ]]; then
            if nvidia-smi >/dev/null 2>&1; then v_ok "driver NVIDIA attivo"; else v_ko "scheda NVIDIA senza driver attivo (sudo ubuntu-drivers install)"; fi
            break
        fi
    done
}

v_accesso_remoto() {
    local dropin=/etc/ssh/sshd_config.d/05-agents-linux-setup.conf
    intestazione accesso-remoto "pc server" || return 0
    if installato openssh-server; then
        if systemctl is-active --quiet ssh || systemctl is-active --quiet ssh.socket; then v_ok "server ssh attivo"; else v_ko "server ssh non attivo"; fi
        if [ -f "$dropin" ]; then
            v_ok "ssh: solo accesso a chiave"
        elif [ -s "$HOME/.ssh/authorized_keys" ]; then
            v_warn "ssh: accetta ancora le password (./setup.sh --sezione accesso-remoto)"
        else
            v_warn "ssh: nessuna chiave in ~/.ssh/authorized_keys, accesso con password"
        fi
    else
        v_info "server ssh non installato"
    fi
    if ha twingate; then
        if [ "$(twingate status 2>/dev/null)" = online ]; then v_ok "Twingate collegato"; else v_warn "Twingate: $(twingate status 2>/dev/null || echo '?') (./login.sh twingate)"; fi
    else
        v_info "client Twingate non installato"
    fi
    if [ "$(scelta accesso.protezioni)" = si ] || [ -f /etc/sysctl.d/90-panic-reboot.conf ]; then
        if bash "$QUI/strumenti/protezioni-remoto.sh" --check >/dev/null 2>&1; then
            v_ok "protezioni dell'accesso remoto (memoria, crash del kernel)"
        else
            v_warn "protezioni dell'accesso remoto incomplete: $QUI/strumenti/protezioni-remoto.sh --check"
        fi
    fi
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep '^twingate-' >/dev/null; then
        v_ok "connector Twingate: $(docker ps -a --format '{{.Names}} {{.Status}}' | grep '^twingate-' | head -1)"
        systemctl --user is-enabled --quiet twingate-connector-watchdog.timer 2>/dev/null \
            && v_ok "connector controllato ogni 5 minuti" || v_warn "controllo del connector non installato (twingate-connector install-watchdog)"
    elif [ "$(scelta accesso.connector)" = si ]; then
        v_warn "connector Twingate scelto ma non creato (./login.sh twingate)"
    fi
}

v_agenti() {
    local s="$HOME/.claude/settings.json" r
    intestazione agenti "pc server" || return 0
    strumento claude "Claude Code" claude --version
    strumento codex "Codex" codex --version
    strumento agy "agy (Antigravity)" agy --version
    if ha copilot && [[ "$(readlink -f "$(command -v copilot)")" != *copilot-shim* ]]; then
        v_ok "Copilot CLI: $(copilot --version 2>/dev/null | head -1)"
    else
        v_ko "Copilot CLI: non trovato (npm install -g @github/copilot)"
    fi
    if [[ "$(command -v node 2>/dev/null)" == "$HOME/.nvm/"* ]]; then v_ok "Node $(node -v) (nvm)"; else v_warn "Node non arriva da nvm: $(command -v node || echo assente)"; fi
    if [ "$(jq -r '.cleanupPeriodDays // empty' "$s" 2>/dev/null)" = 73000 ]; then
        v_ok "Claude Code: chat mai cancellate"
    elif [ "$(scelta agenti.impostazioni-claude)" != no ]; then
        v_ko "Claude Code: chat cancellate dopo 30 giorni (cleanupPeriodDays)"
    fi
    if [ "$(scelta agenti.personali)" = si ]; then
        for r in "${STRUMENTI_PERSONALI[@]}"; do
            if [ -d "$CARTELLA_CODICE/$r/.git" ]; then v_ok "$r in $CARTELLA_CODICE"; else v_ko "$r non clonato (./setup.sh --sezione agenti)"; fi
        done
    fi
}

v_programmi() {
    intestazione programmi "pc server" || return 0
    if [ "$(scelta programmi.sviluppo)" = si ]; then
        strumento docker Docker docker --version
        id -nG "$USER" | grep -w docker >/dev/null && v_ok "$USER nel gruppo docker" || v_warn "$USER non e' nel gruppo docker (o serve un nuovo accesso)"
        strumento pnpm "pnpm (corepack)" pnpm --version
        strumento pipx pipx pipx --version
        strumento psql "client PostgreSQL" psql --version
        [ "$RUOLO" = pc ] && strumento code "VS Code" code --version
    else
        v_info "strumenti di sviluppo non scelti"
    fi
    if [ "$(scelta programmi.microsoft)" = si ]; then
        strumento az "Azure CLI" az version --query '"azure-cli"' -o tsv
        strumento func "Azure Functions Core Tools" func --version
        strumento kubectl kubectl kubectl version --client
        if [ "$RUOLO" = pc ]; then
            [ "$ARCH" = amd64 ] && strumento microsoft-edge "Microsoft Edge" microsoft-edge --version
            installato pgadmin4-desktop && v_ok "pgAdmin" || v_ko "pgAdmin non installato"
        fi
    fi
    [ "$RUOLO" = pc ] || return 0
    if [ "$(scelta programmi.ufficio)" = si ]; then
        case "$(scelta programmi.ufficio.suite)" in
            libreoffice) strumento libreoffice LibreOffice libreoffice --version ;;
            onlyoffice) flatpak info org.onlyoffice.desktopeditors >/dev/null 2>&1 && v_ok "OnlyOffice (Flathub)" || v_ko "OnlyOffice non installato" ;;
        esac
        strumento vlc VLC vlc --version
        strumento copyq CopyQ copyq --version
        strumento timeshift Timeshift timeshift --version
    fi
    if [ "$(scelta programmi.discord)" = si ]; then
        { flatpak info com.discordapp.Discord >/dev/null 2>&1 || installato discord; } && v_ok "Discord" || v_ko "Discord non installato"
    fi
    case "$(scelta programmi.api)" in
        bruno) flatpak info com.usebruno.Bruno >/dev/null 2>&1 && v_ok "Bruno (Flathub)" || v_ko "Bruno non installato" ;;
        postman) flatpak info com.getpostman.Postman >/dev/null 2>&1 && v_ok "Postman (Flathub)" || v_ko "Postman non installato" ;;
    esac
}

v_desktop_remoto() {
    intestazione desktop-remoto "server" || return 0
    if [ -z "$(scelta_sezione desktop-remoto)" ]; then
        v_info "desktop remoto non installato (facoltativo: ./setup.sh --sezione desktop-remoto)"
        return 0
    fi
    ha Xvnc && v_ok "TigerVNC (Xvnc)" || v_ko "Xvnc non installato"
    ha xvfb-run && v_ok "xvfb-run (browser senza schermo)" || v_ko "xvfb-run non installato"
    if ha desktop-remoto; then
        v_ok "comando desktop-remoto ($(desktop-remoto stato 2>/dev/null | head -1))"
    else
        v_ko "comando desktop-remoto non installato"
    fi
    [ -f "$HOME/.claude/skills/desktop-remoto/SKILL.md" ] && v_ok "skill desktop-remoto per Claude Code" || v_ko "skill desktop-remoto non installata"
    [ -s "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-remoto/passwd" ] && v_ok "password VNC scelta" || v_warn "password VNC non scelta (desktop-remoto password)"
}

v_accessi() {
    titolo "Accessi"
    bash "$QUI/login.sh" --elenco | tail -n +2
}

# ---------- via ----------
TUTTE=(base desktop browser terminale protezioni accesso-remoto agenti programmi desktop-remoto accessi)
SCELTE_SEZ=("$@")
for a in "$@"; do
    case "$a" in
        -h|--help) awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
        *) [[ " ${TUTTE[*]} " == *" $a "* ]] || muori "Sezione sconosciuta: $a (${TUTTE[*]})" ;;
    esac
done
[ ${#SCELTE_SEZ[@]} -gt 0 ] || SCELTE_SEZ=("${TUTTE[@]}")

rileva_distro
RUOLO="$(scelta ruolo)"
# Node, npm e quello che c'e' dentro (codex, copilot, pnpm) stanno nel PATH di nvm
carica_nvm >/dev/null 2>&1 || true
echo "🔍 Verifica di agents-linux-setup (solo lettura)"
v_sistema
for s in "${SCELTE_SEZ[@]}"; do
    "v_${s//-/_}"
done
echo
echo "------------------------------------------------"
echo "🏁 Verifica finita: ✅ $N_OK   ⚠️ $N_AVVISI   ❌ $N_KO"
[ "$N_KO" -eq 0 ]
