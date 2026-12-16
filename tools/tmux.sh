#!/bin/bash
# tmux.sh — installa e configura tmux (guida: docs/tmux.md):
#   - il mouse seleziona il testo e lo copia negli appunti del PC (Ctrl+Shift+V o clic centrale), anche
#     nei pannelli dove Claude Code e Codex catturano il mouse; da remoto arriva anche al terminale da
#     cui sei collegato (OSC 52);
#   - nome della chat e della cartella sopra ogni pannello;
#   - salvataggio ogni 15 minuti e ripristino automatico della griglia quando tmux riparte, per esempio
#     dopo un riavvio (plugin tmux-resurrect e tmux-continuum, gestiti da tpm);
#   - a richiesta, tre avvii automatici:
#     1. ogni terminale interattivo (anche ogni ssh) apre la sessione tmux "ufficio" con
#        ~/.local/bin/tmux-ufficio (blocco "tmux autostart" del ~/.bashrc). Il primo terminale si
#        aggancia, gli altri (secondo schermo, tablet) ricevono una VISTA propria (ufficio-2, ...):
#        stesse finestre e pannelli, ma ognuno guarda la finestra che vuole;
#     2. la sessione parte all'accensione, anche senza accesso grafico (da remoto la trovi pronta), e se
#        tmux cade riparte da sola con l'ultimo salvataggio: servizio utente tmux-ufficio.service +
#        "linger" (i servizi dell'utente partono al boot);
#     3. all'accesso grafico si apre il terminale gia' collegato alla sessione
#        (~/.config/autostart/tmux-ufficio-terminal.desktop; xfce4-terminal, gnome-terminal, ...).
#
# Uso:  ./tmux.sh                 installa e chiede per ognuno degli avvii automatici
#       ./tmux.sh --autostart     installa tutti gli avvii automatici senza chiedere
#       ./tmux.sh --no-autostart  nessun avvio automatico nuovo (aggiorna quelli che ci sono), non chiede
# Idempotente. Nome della sessione: TMUX_SESSION (predefinito "ufficio").
# Senza sudo: niente apt ne' servizio di sistema per il salvataggio allo spegnimento, il resto si fa.
# Per togliere gli avvii automatici:
#   1. cancellare dal ~/.bashrc il blocco "tmux autostart"
#   2. systemctl --user disable tmux-ufficio.service  (e, se non serve ad altro: loginctl disable-linger)
#   3. rm ~/.config/autostart/tmux-ufficio-terminal.desktop

# lingua dei messaggi: quella scelta nel setup (en|it), se no quella del sistema
LINGUA="${LINUX_SETUP_LANG:-$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/agents-pc-setup/scelte" "${XDG_CONFIG_HOME:-$HOME/.config}/agents-linux-setup/scelte" 2>/dev/null | sed -n 's/^lingua=//p' | head -n 1 || true)}"
case "$LINGUA" in en|it) ;; *) case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in it*) LINGUA=it ;; *) LINGUA=en ;; esac ;; esac
t() { if [ "$LINGUA" = it ] && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# (prima di set -o pipefail: senza il file delle scelte sed fallisce e lo script si fermerebbe)
set -euo pipefail
USER="${USER:-$(id -un)}"
# macOS: Homebrew instead of apt, pbcopy instead of xclip, ~/.zshrc, launchd instead of systemd
OS="$(uname -s)"

uso() {
    if [ "$LINGUA" = it ]; then
        cat <<EOF
Uso: $0 [--autostart|--no-autostart]
Installa e configura tmux (guida: docs/tmux.md): mouse, copia negli appunti, nome di chat e cartella
sopra ogni pannello, salvataggio ogni 15 minuti e ripristino automatico.
  (niente)        chiede per ognuno degli avvii automatici
  --autostart     installa tutti gli avvii automatici senza chiedere
  --no-autostart  nessun avvio automatico nuovo (aggiorna quelli che ci sono), non chiede
Nome della sessione: TMUX_SESSION (predefinito "ufficio").
EOF
    else
        cat <<EOF
Usage: $0 [--autostart|--no-autostart]
Installs and configures tmux (guide: docs/tmux.md): mouse, copy to the clipboard, chat and folder name
above each pane, save every 15 minutes and automatic restore.
  (nothing)       asks about each automatic start
  --autostart     installs all the automatic starts without asking
  --no-autostart  no new automatic start (updates the existing ones), does not ask
Session name: TMUX_SESSION (default "ufficio").
EOF
    fi
}

TMUX_SESSION="${TMUX_SESSION:-ufficio}"
AUTOSTART="ask"
case "${1:-}" in
    --autostart) AUTOSTART="yes" ;;
    --no-autostart) AUTOSTART="no" ;;
    -h|--help) uso; exit 0 ;;
    "") ;;
    *) uso >&2; exit 2 ;;
esac

echo "🪟 tmux: $(t "installation and configuration..." "installazione e configurazione...")"
# SUDO_OK=0 arriva da setup.sh in modalita' senza sudo
has_sudo() { [ "${SUDO_OK:-}" != 0 ] && { sudo -n true 2>/dev/null || id -nG | grep -wE 'sudo|admin' >/dev/null; }; }
missing=()
for p in tmux git python3; do command -v "$p" >/dev/null 2>&1 || missing+=("$p"); done
if [ ${#missing[@]} -gt 0 ]; then
    if [ "$OS" = Darwin ]; then
        command -v brew >/dev/null 2>&1 || { echo "❌ $(t "Homebrew is missing (https://brew.sh): run mac/setup.sh first." "Manca Homebrew (https://brew.sh): lancia prima mac/setup.sh.")"; exit 1; }
        # git is there with the Command Line Tools
        brew install tmux
    elif has_sudo; then
        sudo apt-get update -q
        sudo apt-get install -y -q tmux git python3
    else
        echo "❌ $(t "Missing ${missing[*]} and there is no sudo here: ask whoever administers the PC to install them." "Mancano ${missing[*]} e qui non c'e' sudo: chiedi a chi amministra il PC di installarli.")"
        exit 1
    fi
fi
[ "$OS" = Darwin ] || command -v xclip >/dev/null 2>&1 || echo "ℹ️ $(t "Without xclip, copying with the mouse goes to the terminal you are connected from (OSC 52), not to the clipboard of this PC." "Senza xclip la copia col mouse va al terminale da cui sei collegato (OSC 52), non agli appunti di questo PC.")"

echo "🔌 $(t "Plugins: tpm, tmux-resurrect (save/restore), tmux-continuum (automatic)..." "Plugin: tpm, tmux-resurrect (salva/ripristina), tmux-continuum (in automatico)...")"
mkdir -p "$HOME/.tmux/plugins"
for plugin in tpm tmux-resurrect tmux-continuum; do
    if [ -d "$HOME/.tmux/plugins/$plugin/.git" ]; then
        echo "✅ $plugin $(t "already there." "gia' presente.")"
    else
        git clone -q --depth 1 "https://github.com/tmux-plugins/$plugin" "$HOME/.tmux/plugins/$plugin"
        echo "✅ $plugin $(t installed. installato.)"
    fi
done

echo "📋 $(t "Program that copies to the PC clipboard (X11 and Wayland)..." "Programma di copia negli appunti del PC (X11 e Wayland)...")"
# tmux lo usa come copy-command. Deve funzionare anche nei pannelli nati senza DISPLAY/XAUTHORITY
# (servizio all'avvio, ssh) e con Wayland, dove il permesso per lo schermo sta in un file con un nome
# casuale diverso a ogni accesso.
COPY_HELPER="$HOME/.local/bin/tmux-copy-clipboard"
mkdir -p "$(dirname "$COPY_HELPER")"
cat > "$COPY_HELPER" <<'EOF'
#!/bin/sh
# Scritto da agents-pc-setup/tools/tmux.sh: rilancialo per aggiornarlo.
# Copia stdin negli appunti dello schermo del PC (Ctrl+Shift+V e clic centrale), con X11 o Wayland.
export DISPLAY="${DISPLAY:-:0}"
run="/run/user/$(id -u)"
if ! xhost >/dev/null 2>&1; then
    # il permesso cambia a ogni accesso: gdm lo mette in gdm/Xauthority, Xwayland di mutter in
    # .mutter-Xwaylandauth.<casuale>, lightdm (XFCE, Mint) in ~/.Xauthority. Si prova dal piu' recente.
    for f in $(ls -t "$run"/.mutter-Xwaylandauth.* "$run"/gdm/Xauthority "$HOME/.Xauthority" 2>/dev/null); do
        if XAUTHORITY="$f" xhost >/dev/null 2>&1; then
            export XAUTHORITY="$f"
            break
        fi
    done
fi
# Il testo come lo vuoi incollare: senza il margine che Claude Code e Codex lasciano a sinistra di ogni
# riga, senza spazi in fondo alle righe ne' righe vuote in fondo, fine riga Linux. Il rientro in piu'
# (codice, elenchi) resta. Argomenti (dal trascinamento col mouse, vedi ~/.tmux.conf): inizio e fine
# della selezione, x y x y; servono a sapere in che colonna parte la prima riga, che di solito comincia
# a meta'. Senza argomenti (copia da tastiera) si toglie solo il rientro comune a tutte le righe.
tmp="$(mktemp)"
python3 -c '
import sys
x0 = 0
if len(sys.argv) == 5:
    sx, sy, ex, ey = map(int, sys.argv[1:])
    x0 = sx if sy < ey else ex if ey < sy else min(sx, ex)
t = sys.stdin.read().replace("\r\n", "\n").replace("\r", "\n")
lines = [l.rstrip() for l in t.split("\n")]
while lines and not lines[-1]:
    lines.pop()
ind = lambda l: len(l) - len(l.lstrip(" \t"))
cols = [ind(l) for l in lines[1:] if l] + ([x0 + ind(lines[0])] if lines and lines[0] else [])
if cols:
    m = min(cols)
    lines = [lines[0][max(0, min(m - x0, ind(lines[0]))):]] + [l[m:] for l in lines[1:]]
sys.stdout.write("\n".join(lines))
' "$@" > "$tmp" 2>/dev/null || cat > "$tmp"
if [ "$(uname -s)" = Darwin ]; then
    # macOS: the clipboard is pbcopy, paste with Cmd+V
    pbcopy < "$tmp"
    tmux display-message "@MSG_COPIED_MAC@" 2>/dev/null
elif ! command -v xclip >/dev/null 2>&1; then
    # PC senza schermo (server): la copia va solo al terminale da cui sei collegato (OSC 52, sotto)
    tmux display-message "@MSG_REMOTE@" 2>/dev/null
elif xhost >/dev/null 2>&1; then
    xclip -in -selection clipboard -f < "$tmp" | xclip -in -selection primary
    tmux display-message "@MSG_COPIED@" 2>/dev/null
else
    tmux display-message "@MSG_TMUX_ONLY@" 2>/dev/null
fi
# anche nel buffer di tmux (Ctrl+b ]) e negli appunti del terminale da cui sei collegato (OSC 52):
# tmux gli ha gia' mandato la copia grezza, questa la sostituisce
tmux load-buffer -w "$tmp" 2>/dev/null
rm -f "$tmp"
exit 0
EOF
# i messaggi che si vedono in tmux, nella lingua scelta adesso
msg_remote="$(t "📋 Copied to the clipboard of the PC you are connected from: paste with Ctrl+V" \
                "📋 Copiato negli appunti del PC da cui sei collegato: incolla con Ctrl+V")"
msg_copied="$(t "📋 Copied: paste with Ctrl+Shift+V" "📋 Copiato: incolla con Ctrl+Shift+V")"
msg_copied_mac="$(t "📋 Copied: paste with Cmd+V" "📋 Copiato: incolla con Cmd+V")"
msg_tmux_only="$(t "⚠️ Copied only in tmux (Ctrl+b ]): the PC screen cannot be reached" \
                   "⚠️ Copiato solo in tmux (Ctrl+b ]): lo schermo del PC non e' raggiungibile")"
copy_script="$(cat "$COPY_HELPER")"
copy_script="${copy_script//@MSG_REMOTE@/"$msg_remote"}"
copy_script="${copy_script//@MSG_COPIED@/"$msg_copied"}"
copy_script="${copy_script//@MSG_COPIED_MAC@/"$msg_copied_mac"}"
copy_script="${copy_script//@MSG_TMUX_ONLY@/"$msg_tmux_only"}"
printf '%s\n' "$copy_script" > "$COPY_HELPER"
chmod 755 "$COPY_HELPER"
echo "✅ $COPY_HELPER"

echo "📝 $(t "Configuration" "Configurazione") ~/.tmux.conf..."
TMP_CONF="$(mktemp)"
cat <<'EOT' > "$TMP_CONF"
# Scritto da agents-pc-setup/tools/tmux.sh: rilancialo per aggiornarlo (la copia di prima resta accanto).
set -g mouse on
# terminale a 256 colori: con il "screen" predefinito il ~/.bashrc di Ubuntu non colora il prompt
set -g default-terminal "@DEFAULT_TERMINAL@"
# colori a 24 bit (Claude Code, Codex) se il terminale li ha
set -as terminal-features ",xterm-256color:RGB"
# spazio per il nome della sessione nella barra: "[ufficio-2]" non viene tagliato
set -g status-left-length 20
# righe da rileggere scorrendo in ogni pannello (predefinite 2000); vale per i pannelli aperti dopo
set -g history-limit 50000
# la selezione col mouse va negli appunti del PC: Ctrl+Shift+V o clic centrale. Il programma trova
# da solo lo schermo e il permesso, con X11 o Wayland, anche dai pannelli aperti da remoto
set -s copy-command '$HOME/.local/bin/tmux-copy-clipboard'
# variabili prese dal terminale che si aggancia (quelle predefinite + WAYLAND_DISPLAY): con l'accesso
# grafico la sessione nata all'accensione riceve schermo, permesso X e agent ssh. I pannelli gia'
# aperti le riprendono prima di ogni comando (blocco "tmux autostart" del ~/.bashrc)
set -g update-environment "DISPLAY KRB5CCNAME SSH_ASKPASS SSH_AUTH_SOCK SSH_AGENT_PID SSH_CONNECTION WINDOWID XAUTHORITY WAYLAND_DISPLAY"
# trascinare seleziona sempre con tmux, anche dove Claude e Codex catturano il mouse
bind -n MouseDrag1Pane if -F '#{pane_in_mode}' { send -M } { copy-mode -M }
# fine del trascinamento: copia passando dove comincia e finisce la selezione, cosi' il programma di copia
# toglie il margine di Claude anche quando la selezione parte a meta' riga
bind -T copy-mode MouseDragEnd1Pane send -X copy-pipe-and-cancel '$HOME/.local/bin/tmux-copy-clipboard #{selection_start_x} #{selection_start_y} #{selection_end_x} #{selection_end_y}'
bind -T copy-mode-vi MouseDragEnd1Pane send -X copy-pipe-and-cancel '$HOME/.local/bin/tmux-copy-clipboard #{selection_start_x} #{selection_start_y} #{selection_end_x} #{selection_end_y}'

# intestazione sopra ogni pannello: nome della chat (Claude Code e Codex lo scrivono nel titolo del
# terminale; per Claude si cambia con /rename) o, dove c'e' solo la shell, il comando, e sempre, in
# grassetto, il nome della cartella. Il numero del pannello attivo e' evidenziato.
set -g pane-border-status top
set -g pane-border-format '#{?pane_active,#[reverse],} #{pane_index} #[default] #{?#{||:#{m/r:^(bash|zsh|sh|dash|fish)$,#{pane_current_command}},#{||:#{==:#{pane_title},},#{==:#{pane_title},#{host}}}},#{pane_current_command},#{=/60/…:pane_title}} · #[bold]#{b:pane_current_path}#[nobold] '
# nella barra in basso titolo e cartella del pannello attivo: servono con lo zoom
set -g status-right-length 80
set -g status-right '#{?window_bigger,[#{window_offset_x}#,#{window_offset_y}] ,}"#{?#{||:#{m/r:^(bash|zsh|sh|dash|fish)$,#{pane_current_command}},#{||:#{==:#{pane_title},},#{==:#{pane_title},#{host}}}},#{pane_current_command},#{=/40/…:pane_title}}" #[bold]#{=/20/…:#{b:pane_current_path}}#[nobold] %H:%M %d-%b-%y'

# salvataggio e ripristino: Ctrl+b Ctrl+s salva, Ctrl+b Ctrl+r ripristina a mano;
# in automatico salva ogni 15 minuti e ripristina l'ultimo salvataggio quando tmux riparte
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'tmux-plugins/tmux-continuum'
# rimette anche il testo che si vedeva nei pannelli
set -g @resurrect-capture-pane-contents 'on'
# dopo il ripristino riapre Claude e Codex nei loro pannelli, con la scelta della conversazione
set -g @resurrect-processes '"claude->claude --resume" "~bin/codex->codex resume"'
set -g @continuum-restore 'on'
set -g @continuum-save-interval '15'
# deve restare l'ultima riga
run '~/.tmux/plugins/tpm/tpm'
EOT
# macOS's own ncurses has no tmux-256color: programs in the panes would not know the terminal
conf="$(cat "$TMP_CONF")"
if [ "$OS" = Darwin ]; then conf="${conf//@DEFAULT_TERMINAL@/screen-256color}"; else conf="${conf//@DEFAULT_TERMINAL@/tmux-256color}"; fi
printf '%s\n' "$conf" > "$TMP_CONF"
if [ -f "$HOME/.tmux.conf" ] && cmp -s "$TMP_CONF" "$HOME/.tmux.conf"; then
    echo "✅ ~/.tmux.conf $(t "already up to date." "gia' aggiornato.")"
    rm -f "$TMP_CONF"
else
    if [ -f "$HOME/.tmux.conf" ]; then
        BACKUP="$HOME/.tmux.conf.bak-$(date +%Y%m%d-%H%M%S)"
        cp "$HOME/.tmux.conf" "$BACKUP"
        echo "ℹ️ $(t "Previous configuration saved in" "Configurazione precedente salvata in") $BACKUP"
    fi
    mv "$TMP_CONF" "$HOME/.tmux.conf"
    echo "✅ ~/.tmux.conf $(t written. scritto.)"
fi
# se tmux e' gia' in esecuzione la configurazione vale subito, senza chiudere le sessioni
if tmux list-sessions >/dev/null 2>&1; then
    tmux source-file "$HOME/.tmux.conf" && echo "✅ $(t "Configuration reloaded in the open sessions." "Configurazione ricaricata nelle sessioni aperte.")"
fi

# $1 = domanda (gia' nella lingua scelta). Risponde da solo con --autostart/--no-autostart; senza
# terminale vale "no".
ask_yes() {
    case "$AUTOSTART" in
        yes) return 0 ;;
        no) return 1 ;;
    esac
    if [ ! -t 0 ]; then
        echo "ℹ️ $(t "No interactive terminal: skipping the question (run again with --autostart to install it)." "Nessun terminale interattivo: salto la domanda (rilanciare con --autostart per installarlo).")"
        return 1
    fi
    local answer
    read -r -p "   $1 $(t "[Y/n]" "[S/n]") " answer || answer=""
    case "$answer" in
        [nN]*) return 1 ;;
        *) return 0 ;;
    esac
}

echo "🪟 $(t "Program that opens the session in the terminal (one view per screen)..." "Programma che apre la sessione nel terminale (una vista per ogni schermo)...")"
OPEN_HELPER="$HOME/.local/bin/tmux-$TMUX_SESSION"
cat > "$OPEN_HELPER" <<'EOF'
#!/bin/sh
# Scritto da agents-pc-setup/tools/tmux.sh: rilancialo per aggiornarlo.
# Apre la sessione tmux in questo terminale:
#   - il primo terminale (nessuno agganciato alla sessione) si aggancia alla sessione stessa;
#   - i terminali successivi (secondo schermo, tablet) ricevono una VISTA: una sessione dello stesso
#     gruppo (nome-2, nome-3, ...) con le stesse finestre e gli stessi pannelli, ma con la sua finestra
#     corrente. Chiudendo il terminale la vista sparisce; finestre e programmi restano.
S="${TMUX_SESSION:-@SESSION@}"
if ! tmux has-session -t "=$S" 2>/dev/null; then
    exec tmux new-session -s "$S"
fi
# terminali agganciati a una sessione. Non conta i client in control mode (per esempio un pannello
# web che guarda i pannelli senza occupare la sessione)
terminals() { tmux list-clients -t "=$1" -F '#{?client_control_mode,,x}' 2>/dev/null | grep -c x; }
# viste rimaste senza terminale (per esempio ripristinate dopo un riavvio): non servono piu'
tmux list-sessions -F '#{session_name}' 2>/dev/null | while read -r name; do
    case "$name" in
        "$S"-[0-9]*) [ "$(terminals "$name")" = 0 ] && tmux kill-session -t "=$name" ;;
    esac
done
if [ "$(terminals "$S")" = 0 ]; then
    exec tmux attach-session -t "=$S"
fi
n=2
while tmux has-session -t "=$S-$n" 2>/dev/null; do n=$((n + 1)); done
# la vista parte su una finestra che nessun altro terminale sta guardando (cosi' ogni schermo mostra
# altro); se le guardano gia' tutte, ne crea una nuova, che poi resta anche quando chiudi il terminale
shown=" $(tmux list-clients -F '#{?client_control_mode,,#{window_index}}' | tr '\n' ' ') "
free=""
for w in $(tmux list-windows -t "=$S:" -F '#{window_index}'); do
    case "$shown" in
        *" $w "*) ;;
        *) free="$w"; break ;;
    esac
done
if [ -n "$free" ]; then
    exec tmux new-session -t "=$S" -s "$S-$n" \; set-option destroy-unattached on \; select-window -t ":$free"
fi
exec tmux new-session -t "=$S" -s "$S-$n" \; set-option destroy-unattached on \; new-window
EOF
# no "sed -i": on macOS it wants an argument more
helper="$(cat "$OPEN_HELPER")"
printf '%s\n' "${helper//@SESSION@/$TMUX_SESSION}" > "$OPEN_HELPER"
chmod 755 "$OPEN_HELPER"
echo "✅ $OPEN_HELPER"

echo "⌨️ 1. $(t "Automatic start of tmux when a terminal opens..." "Avvio automatico di tmux all'apertura del terminale...")"
# macOS: zsh (its default shell) reads ~/.zshrc; on Linux ~/.bashrc, whose block also refreshes DISPLAY/XAUTHORITY
if [ "$OS" = Darwin ]; then RC="$HOME/.zshrc"; else RC="$HOME/.bashrc"; fi
RC_NAME="~/${RC##*/}"
touch "$RC"
BASHRC_BLOCK="# >>> tmux autostart >>>
# Ogni terminale interattivo (anche ogni ssh) apre la sessione tmux: il primo si aggancia, gli altri
# ricevono una vista propria (agents-pc-setup/tools/tmux.sh)
if [[ -n \"\$PS1\" ]] && [[ -z \"\$TMUX\" ]]; then
    \"\$HOME/.local/bin/tmux-$TMUX_SESSION\"
fi
# Dentro tmux: riprende schermo, permesso X e agent ssh dalla sessione a ogni prompt e, con la trappola
# DEBUG (una volta per riga di comando), anche appena prima di eseguire il comando. Un pannello nato
# all'accensione (prima dell'accesso grafico) altrimenti non apre il browser (az login, gh auth login),
# non copia e incolla immagini e non usa la chiave ssh sbloccata dal desktop
if [[ -n \"\$PS1\" ]] && [[ -n \"\$TMUX\" ]]; then
    _tmux_env_refresh() {
        local l
        while IFS= read -r l; do
            case \"\$l\" in DISPLAY=*|XAUTHORITY=*|WAYLAND_DISPLAY=*|SSH_AUTH_SOCK=*) export \"\$l\" ;; esac
        done < <(tmux show-environment 2>/dev/null)
    }
    PROMPT_COMMAND=\"_tmux_env_refresh\${PROMPT_COMMAND:+;\$PROMPT_COMMAND}\"
    if [[ -z \"\$(trap -p DEBUG)\" ]]; then
        _tmux_env_prima() { [[ -n \"\$_tmux_env_fatto\" ]] || { _tmux_env_fatto=1; _tmux_env_refresh; }; }
        trap _tmux_env_prima DEBUG
        PROMPT_COMMAND=\"\$PROMPT_COMMAND;_tmux_env_fatto=\"
    fi
fi
# <<< tmux autostart <<<"
if [ "$RC" = "$HOME/.zshrc" ]; then
    BASHRC_BLOCK="# >>> tmux autostart >>>
# Every ssh login opens the tmux session: the first one attaches, the others get a view of their own
# (agents-pc-setup/tools/tmux.sh). Only over ssh: from a local terminal of this Mac you ssh to the other
# PCs, and their tmux would end up inside this one. Locally: tmux-$TMUX_SESSION
if [[ -o interactive ]] && [[ -z \"\$TMUX\" ]] && [[ -n \"\$SSH_CONNECTION\" ]]; then
    \"\$HOME/.local/bin/tmux-$TMUX_SESSION\"
fi
# <<< tmux autostart <<<"
fi
if BLOCK="$BASHRC_BLOCK" python3 -c 'import os, sys; sys.exit(os.environ["BLOCK"] not in open(sys.argv[1]).read())' "$RC"; then
    echo "✅ $(t "Automatic start already up to date in $RC_NAME." "Avvio automatico gia' aggiornato nel $RC_NAME.")"
elif grep -Fq "# >>> tmux autostart >>>" "$RC"; then
    # versione precedente del blocco: la sostituisco con quella nuova
    cp "$RC" "$RC.bak-$(date +%Y%m%d-%H%M%S)"
    BLOCK="$BASHRC_BLOCK" python3 - "$RC" <<'PY'
import os, re, sys
path = sys.argv[1]
s = open(path).read()
s = re.sub(r"# >>> tmux autostart >>>\n.*?# <<< tmux autostart <<<\n?", lambda _: os.environ["BLOCK"] + "\n", s, count=1, flags=re.S)
open(path, "w").write(s)
PY
    echo "✅ $(t "Automatic start updated in $RC_NAME (previous copy in $RC_NAME.bak-*)." "Avvio automatico aggiornato nel $RC_NAME (copia di prima in $RC_NAME.bak-*).")"
elif grep -Eq '^[^#]*tmux +(attach|new)' "$RC"; then
    echo "⚠️ $(t "$RC_NAME has a tmux start written by hand: leaving it alone." "Nel $RC_NAME c'e' un avvio di tmux scritto a mano: non lo tocco.")"
    echo "   $(t "Replace it with: \"\$HOME/.local/bin/tmux-$TMUX_SESSION\" and run this script again." "Sostituiscilo con: \"\$HOME/.local/bin/tmux-$TMUX_SESSION\" e rilancia questo script.")"
else
    echo "   $(t "Every new terminal opens the tmux session \"$TMUX_SESSION\": the first one attaches, the others" "Ogni nuovo terminale apre la sessione tmux \"$TMUX_SESSION\": il primo si aggancia, gli altri")"
    echo "   $(t "get a view of their own. Closing the window keeps the session alive." "ricevono una vista propria. Chiudendo la finestra la sessione resta viva.")"
    if ask_yes "$(t "Install the automatic start in $RC_NAME?" "Installare l'avvio automatico nel $RC_NAME?")"; then
        printf '\n%s\n' "$BASHRC_BLOCK" >> "$RC"
        echo "✅ $(t "Automatic start added to $RC_NAME: it applies from the next terminal." "Avvio automatico aggiunto al $RC_NAME: vale dal prossimo terminale.")"
    else
        echo "ℹ️ $(t "Automatic start not installed." "Avvio automatico non installato.")"
    fi
fi

if [ "$OS" = Darwin ]; then
    echo "🚀 2. $(t "tmux session at login (launchd)..." "Sessione tmux all'accesso (launchd)...")"
    LABEL="com.agents-pc-setup.tmux-$TMUX_SESSION"
    PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
    TMUX_BIN="$(command -v tmux)"
    if [ -f "$PLIST" ] || ask_yes "$(t "Start the session \"$TMUX_SESSION\" at login?" "Avviare la sessione \"$TMUX_SESSION\" all'accesso?")"; then
        mkdir -p "$(dirname "$PLIST")"
        TMP_PLIST="$(mktemp)"
        cat > "$TMP_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Written by agents-pc-setup/tools/tmux.sh: run it again to update it. -->
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/sh</string><string>-c</string>
        <string>$TMUX_BIN has-session -t =$TMUX_SESSION 2&gt;/dev/null || $TMUX_BIN new-session -d -s $TMUX_SESSION -x 200 -y 50</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict><key>PATH</key><string>$(dirname "$TMUX_BIN"):$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
    <key>RunAtLoad</key><true/>
</dict>
</plist>
EOF
        if [ -f "$PLIST" ] && cmp -s "$TMP_PLIST" "$PLIST"; then rm -f "$TMP_PLIST"; else mv "$TMP_PLIST" "$PLIST"; echo "✅ $PLIST $(t written. scritto.)"; fi
        launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
        if launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null; then
            echo "✅ $(t "The session starts at every login." "La sessione parte a ogni accesso.")"
        else
            echo "ℹ️ $(t "The session starts from the next login." "La sessione parte dal prossimo accesso.")"
        fi
        # after a restart the session starts at the first login: what that takes depends on FileVault
        if fdesetup status 2>/dev/null | grep -q 'FileVault is On'; then
            echo "ℹ️ $(t "FileVault is on: after a restart the Mac waits for the password before starting; unlocking it is also the login, so the session starts then. Restarting from remote: sudo fdesetup authrestart (the next boot unlocks by itself, once)." \
                         "FileVault e' attivo: dopo un riavvio il Mac aspetta la password prima di partire; sbloccarlo vale anche come accesso, quindi la sessione parte li'. Riavviare da remoto: sudo fdesetup authrestart (al riavvio si sblocca da solo, una volta).")"
        else
            echo "ℹ️ $(t "After a restart the session starts at login: for a Mac reached from remote, turn on automatic login (System Settings > Users & Groups > Automatically log in as)." \
                         "Dopo un riavvio la sessione parte all'accesso: per un Mac da raggiungere da remoto, attiva l'accesso automatico (Impostazioni di Sistema > Utenti e gruppi > Accesso automatico).")"
        fi
    else
        echo "ℹ️ $(t "Start at login not installed." "Avvio all'accesso non installato.")"
    fi
    echo "✅ $(t "tmux installed and configured." "tmux installato e configurato.")"
    exit 0
fi

echo "🚀 2. $(t "tmux session when the PC starts, and back up if it dies..." "Sessione tmux all'accensione del PC, e di nuovo in piedi se cade...")"
UNIT_NAME="tmux-$TMUX_SESSION.service"
UNIT_FILE="$HOME/.config/systemd/user/$UNIT_NAME"
TMUX_BIN="$(command -v tmux)"
linger_on() { [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = "yes" ]; }
if ! systemctl --user show-environment >/dev/null 2>&1; then
    # per esempio in un container, o in una sessione senza il gestore dei servizi dell'utente
    echo "ℹ️ $(t "The user service manager (systemd --user) does not answer: skipping the start at power-on." "Il gestore dei servizi dell'utente (systemd --user) non risponde: salto l'avvio all'accensione.")"
    INSTALL_UNIT=0
elif systemctl --user is-enabled --quiet "$UNIT_NAME" 2>/dev/null && linger_on; then
    echo "✅ $(t "Service $UNIT_NAME already enabled at power-on." "Servizio $UNIT_NAME gia' abilitato all'accensione.")"
    INSTALL_UNIT=1
else
    echo "   $(t "At power-on the session \"$TMUX_SESSION\" starts by itself with the saved layout, even without" "All'accensione parte da sola la sessione \"$TMUX_SESSION\" con la griglia salvata, anche senza")"
    echo "   $(t "a graphical login: from remote you find it ready. If tmux dies (out of memory, graphical" "accesso grafico: da remoto la trovi gia' pronta. Se tmux cade (memoria esaurita, sessione")"
    echo "   $(t "session closed) it starts again by itself from the last save." "grafica chiusa) riparte da solo con l'ultimo salvataggio.")"
    if ask_yes "$(t "Install the session start at power-on?" "Installare l'avvio della sessione all'accensione?")"; then
        INSTALL_UNIT=1
    else
        INSTALL_UNIT=0
        echo "ℹ️ $(t "Start at power-on not installed." "Avvio all'accensione non installato.")"
    fi
fi
if [ "$INSTALL_UNIT" -eq 1 ]; then
    mkdir -p "$(dirname "$UNIT_FILE")"
    TMP_UNIT="$(mktemp)"
    UNIT_DESC="$(t "tmux session \"$TMUX_SESSION\": starts at power-on and restarts if it dies" \
                   "Sessione tmux \"$TMUX_SESSION\": parte all'accensione e riparte se cade")"
    cat > "$TMP_UNIT" <<EOF
# Scritto da agents-pc-setup/tools/tmux.sh: rilancialo per aggiornarlo.
[Unit]
Description=$UNIT_DESC
Documentation=man:tmux(1)

[Service]
Type=forking
# lo schermo del PC per xclip e per le app grafiche lanciate dai pannelli
Environment=DISPLAY=:0
# se tmux e' gia' aperto (per esempio da un terminale) il servizio non parte: niente doppioni
ExecCondition=/bin/sh -c '! $TMUX_BIN list-sessions >/dev/null 2>&1'
# il PID del server va nel file: senza, systemd non sa chi sorvegliare e non lo rilancerebbe
ExecStart=/bin/sh -c '$TMUX_BIN new-session -d -s $TMUX_SESSION -x 200 -y 50 && $TMUX_BIN display-message -p "#{pid}" > "%t/$UNIT_NAME.pid"'
PIDFile=%t/$UNIT_NAME.pid
# Il salvataggio allo spegnimento NON sta qui: a quel punto systemd chiude i pannelli insieme a
# questo servizio, e il salvataggio li leggerebbe gia' morti (cartella e comando vuoti).
# Lo fa tmux-save-at-shutdown-$USER.service, di sistema, che si ferma prima del gestore dell'utente.
# Il "-" ignora gli errori: systemd esegue lo stop anche se il server e' gia' morto
ExecStop=-$TMUX_BIN kill-server
# ucciso (per esempio dalla memoria esaurita) riparte; chiuso a mano con kill-server no
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
    if [ -f "$UNIT_FILE" ] && cmp -s "$TMP_UNIT" "$UNIT_FILE"; then
        rm -f "$TMP_UNIT"
    else
        mv "$TMP_UNIT" "$UNIT_FILE"
        echo "✅ $UNIT_FILE $(t written. scritto.)"
    fi
    systemctl --user daemon-reload
    systemctl --user enable --quiet "$UNIT_NAME"
    # "linger": il gestore dei servizi dell'utente parte al boot, senza aspettare l'accesso
    if ! linger_on; then
        loginctl enable-linger "$USER" 2>/dev/null || { has_sudo && sudo loginctl enable-linger "$USER"; } \
            || echo "⚠️ $(t "linger not enabled (the admin must run: sudo loginctl enable-linger $USER): the session starts at the first login." "linger non attivato (serve l'admin: sudo loginctl enable-linger $USER): la sessione parte al primo accesso.")"
    fi
    # salvataggio allo spegnimento: servizio di sistema che si ferma PRIMA del gestore dell'utente
    # (l'arresto va in ordine inverso: After=user@UID vuol dire "fermati prima"), quando i pannelli
    # sono ancora vivi. Se un pannello e' gia' chiuso (cartella vuota) non salva: meglio l'ultimo
    # salvataggio automatico che uno a meta'.
    SAVE_UNIT="/etc/systemd/system/tmux-save-at-shutdown-$USER.service"
    TMP_SAVE="$(mktemp)"
    SAVE_DESC="$(t "Saves the tmux layout of $USER before shutdown" "Salva la griglia tmux di $USER prima dello spegnimento")"
    cat > "$TMP_SAVE" <<EOF
# Scritto da agents-pc-setup/tools/tmux.sh: rilancialo per aggiornarlo.
[Unit]
Description=$SAVE_DESC
After=user@$(id -u).service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
ExecStop=-/usr/sbin/runuser -u $USER -- /bin/sh -c '$TMUX_BIN list-panes -a -F "#{pane_current_path}" | grep -qx "" || HOME=$HOME $HOME/.tmux/plugins/tmux-resurrect/scripts/save.sh quiet'
TimeoutStopSec=30

[Install]
WantedBy=multi-user.target
EOF
    if [ -f "$SAVE_UNIT" ] && cmp -s "$TMP_SAVE" "$SAVE_UNIT"; then
        rm -f "$TMP_SAVE"
    elif has_sudo; then
        sudo install -m 0644 "$TMP_SAVE" "$SAVE_UNIT"
        rm -f "$TMP_SAVE"
        sudo systemctl daemon-reload
        echo "✅ $SAVE_UNIT $(t written. scritto.)"
    else
        rm -f "$TMP_SAVE"
    fi
    if [ -f "$SAVE_UNIT" ]; then
        if has_sudo; then
            systemctl is-enabled --quiet "$(basename "$SAVE_UNIT")" 2>/dev/null || sudo systemctl enable --quiet "$(basename "$SAVE_UNIT")"
            systemctl is-active --quiet "$(basename "$SAVE_UNIT")" || sudo systemctl start "$(basename "$SAVE_UNIT")"
        fi
        echo "✅ $(t "Saving the layout at shutdown is active." "Salvataggio della griglia allo spegnimento attivo.")"
    else
        echo "ℹ️ $(t "No save at shutdown (system service, needs sudo): the automatic one every 15 minutes remains." "Niente salvataggio allo spegnimento (servizio di sistema, serve sudo): resta quello automatico ogni 15 minuti.")"
    fi
    if systemctl --user is-active --quiet "$UNIT_NAME"; then
        echo "✅ $(t "Service $UNIT_NAME active." "Servizio $UNIT_NAME attivo.")"
    elif tmux has-session -t "$TMUX_SESSION" 2>/dev/null; then
        # la sessione di adesso e' nata da un terminale: il servizio la prende dal prossimo avvio
        echo "✅ $(t "Service enabled: the session open now stays as it is, from the next boot the service manages it." "Servizio abilitato: la sessione aperta adesso resta com'e', dal prossimo avvio la gestisce lui.")"
    else
        systemctl --user start "$UNIT_NAME"
        echo "✅ $(t "Service $UNIT_NAME started." "Servizio $UNIT_NAME avviato.")"
    fi
fi

echo "🖥️ 3. $(t "Terminal at graphical login, already attached to the session..." "Terminale all'accesso grafico, gia' collegato alla sessione...")"
DESKTOP_FILE="$HOME/.config/autostart/tmux-$TMUX_SESSION-terminal.desktop"
# comando del terminale del desktop di questo PC
TERM_EXEC=""
if command -v xfce4-terminal >/dev/null 2>&1; then TERM_EXEC="xfce4-terminal -x $OPEN_HELPER"
elif command -v gnome-terminal >/dev/null 2>&1; then TERM_EXEC="gnome-terminal -- $OPEN_HELPER"
elif command -v mate-terminal >/dev/null 2>&1; then TERM_EXEC="mate-terminal -x $OPEN_HELPER"
elif command -v x-terminal-emulator >/dev/null 2>&1; then TERM_EXEC="x-terminal-emulator -e $OPEN_HELPER"
fi
write_desktop_file() {
    mkdir -p "$(dirname "$DESKTOP_FILE")"
    cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=tmux terminal $TMUX_SESSION
Name[it]=Terminale tmux $TMUX_SESSION
Comment=Opens the terminal attached to the tmux session "$TMUX_SESSION" (agents-pc-setup/tools/tmux.sh)
Comment[it]=Apre il terminale collegato alla sessione tmux "$TMUX_SESSION" (agents-pc-setup/tools/tmux.sh)
Exec=$TERM_EXEC
Icon=utilities-terminal
X-GNOME-Autostart-enabled=true
EOF
}
if [ -z "$TERM_EXEC" ]; then
    echo "ℹ️ $(t "No graphical terminal on this PC: skipping." "Nessun terminale grafico su questo PC: salto.")"
elif [ -f "$DESKTOP_FILE" ] && grep -Fqx "Exec=$TERM_EXEC" "$DESKTOP_FILE"; then
    echo "✅ $(t "Terminal at login already configured." "Terminale all'accesso gia' configurato.")"
elif [ -f "$DESKTOP_FILE" ]; then
    write_desktop_file
    echo "✅ $(t "Terminal at login updated" "Terminale all'accesso aggiornato") ($TERM_EXEC)."
elif ask_yes "$(t "Open the terminal with tmux at graphical login?" "Aprire il terminale con tmux all'accesso grafico?")"; then
    write_desktop_file
    echo "✅ $(t "At the next login the terminal opens on the session \"$TMUX_SESSION\"." "Al prossimo accesso si apre il terminale sulla sessione \"$TMUX_SESSION\".")"
else
    echo "ℹ️ $(t "Terminal at login not configured." "Terminale all'accesso non configurato.")"
fi

echo "✅ $(t "tmux installed and configured." "tmux installato e configurato.")"
