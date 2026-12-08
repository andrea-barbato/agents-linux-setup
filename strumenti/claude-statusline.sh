#!/bin/bash
# Status line di Claude Code: utente@host:cartella [modello] ctx %/grandezza 5h % 7d % effort nome-sessione.
# Copiata in ~/.claude/statusline-command.sh dalla sezione agenti di agents-linux-setup; Claude Code le passa
# lo stato della sessione in JSON su stdin.
# punto decimale anche con la lingua italiana (printf %.0f di 12.3)
export LC_NUMERIC=C
input=$(cat)
j() { echo "$input" | jq -r "$1 // empty"; }
cwd=$(j '.workspace.current_dir')
model=$(j '.model.display_name')
ctx=$(j '.context_window.used_percentage')
sz=$(j '.context_window.context_window_size')
h5=$(j '.rate_limits.five_hour.used_percentage')
d7=$(j '.rate_limits.seven_day.used_percentage')
eff=$(j '.effort.level')
name=$(j '.session_name')
printf '\033[1;32m%s@%s\033[0m:\033[1;34m%s\033[0m' "$(whoami)" "$(hostname)" "$cwd"
[ -n "$model" ] && printf ' \033[33m[%s]\033[0m' "$model"
if [ -n "$ctx" ]; then
    printf ' \033[36mctx %.0f%%\033[0m' "$ctx"
    [ -n "$sz" ] && printf '\033[36m/%s\033[0m' "$(awk -v n="$sz" 'BEGIN{ if (n>=1000000) printf "%gM", n/1000000; else printf "%gk", n/1000 }')"
fi
[ -n "$h5" ] && printf ' \033[35m5h %.0f%%\033[0m' "$h5"
[ -n "$d7" ] && printf ' \033[35m7d %.0f%%\033[0m' "$d7"
[ -n "$eff" ] && printf ' \033[34meffort:%s\033[0m' "$eff"
[ -n "$name" ] && printf ' \033[32m%s\033[0m' "$name"
echo
