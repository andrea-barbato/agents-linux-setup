# Cosa installare

Italiano · [English](STRUMENTI.en.md)

Una guida per scegliere. Il modo più comodo è farla leggere a un agent: apri Claude Code, Codex o agy
nella cartella `agents-pc-setup` e chiedigli cosa installare su questo PC (legge questa pagina e
l'`AGENTS.md` del repository).

## I profili

| Profilo | Il PC… | Cosa installa |
|---|---|---|
| **remoto** | lavora e lo raggiungi dagli altri PC | tmux con la sessione all'avvio, ssh solo a chiave, niente sospensione, una strada per entrare, gli agent con le regole globali, gli strumenti per agenti di base |
| **postazione** | apre gli altri PC | chiave ssh, client della rete (WireGuard, Tailscale, Twingate), le icone dei PC remoti, un terminale comodo |
| **entrambi** | tutte e due le cose | le due liste insieme |

Si sceglie al primo giro: `./setup.sh --profile …` su Ubuntu, `./mac/setup.sh --profile …` sul Mac. Su
Ubuntu le sezioni fuori dal profilo sono extra: chieste con la risposta no.

## Già nell'installazione

| Cosa | A cosa serve | Profilo |
|---|---|---|
| **tmux** | gli agent restano vivi quando chiudi il terminale; da remoto ritrovi la stessa griglia; salvata ogni 15 minuti e ripristinata dopo un riavvio ([guida](tmux.md)) | remoto (con la sessione all'avvio), postazione (solo la configurazione) |
| **Claude Code, Codex, agy** | gli agent: se ne scelgono nessuno, uno o più | remoto (tutti e tre proposti), postazione (proposto Claude Code, per chiedergli aiuto) |
| **regole globali** (`tools/agent-rules.sh`) | in `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`: script e file degli agent in inglese, sudo solo in una finestra tmux, provenienza in fondo alle pull request | remoto |
| **claude-account** ([agents-account-switcher](https://github.com/andrea-barbato/agents-account-switcher)) | più abbonamenti Claude Code sullo stesso PC, con la stessa cronologia e configurazione | remoto, se c'è Claude |
| **ricerca nelle chat** ([agents-chat-search](https://github.com/andrea-barbato/agents-chat-search)) | cerca e rilegge le chat di Claude Code, Codex, Copilot e agy dal terminale; la regola della provenienza la usa per trovare la chat | remoto |
| **bridge Telegram/Discord** (agents-telegram-discord-bridge, privato) | parli con le sessioni degli agent dal telefono; serve tmux | remoto |
| **codex-autoresume** ([agents-codex-autoresume](https://github.com/andrea-barbato/agents-codex-autoresume)) | riprende da solo le sessioni Codex quando il limite d'uso si azzera | remoto, se c'è Codex |
| **ssh solo a chiave, niente sospensione** | il PC resta raggiungibile e acceso con l'alimentatore | remoto |
| **strada per entrare** | VPN del router (per esempio WireGuard sul FRITZ!Box: sul PC non serve niente, solo ssh e un indirizzo fisso), connector Twingate o Tailscale | remoto |
| **chiave ssh, WireGuard/Tailscale/Twingate** | entrare negli altri PC | postazione |
| **PC remoti** (`remote-pcs`, con kitty) | un'icona per ogni PC: apre un terminale già collegato al suo tmux, con le porte inoltrate ([guida](remote-pcs.md)). Su Ubuntu icone `.desktop`; su macOS icone `.app` in `~/Applications` | postazione |

## Da aggiungere se ti serve

| Cosa | Quando | Come |
|---|---|---|
| **Protezioni della memoria**: zram, earlyoom, tetto di memoria per sessione di Claude Code, hook che ferma i test pesanti | sul PC dove gli agent lanciano test, soprattutto con poca RAM. Sulla postazione non servono | Ubuntu: `./setup.sh --section protections`, oppure `tools/system-memory.sh` (zram, earlyoom, sysctl; sudo) e `tools/agent-memory.sh` (tetto e hook, senza sudo). Non sul Mac |
| **agents-test-queue** (privato) | gli agent lavorano su un server o un PC debole: le suite pesanti girano su un PC più forte, che le prende via ssh e le prova in Docker isolato | sul server Python 3 e git, sul PC che esegue Docker; istruzioni nel suo README |
| **agents-mailbox** (privato) | più agent sullo stesso account Linux che si passano messaggi (agents-test-queue la usa per dire «esito pronto») | Bash, GNU coreutils, flock; solo Linux |
| **agents-chat-port** (privato) | spostare una chat di Claude Code o Codex su un altro computer, tagliarla a un punto precedente o convertirla tra agent | `./install.sh` nel repository (Python 3, Linux o macOS) |
| **agents-app-bridge** (privato) | far parlare le tue app con una sessione Claude Code o Codex aperta, attraverso una piccola API HTTP locale | `./install.sh` (serve Go 1.26 per compilarlo; Linux, macOS non ancora provato) |
| **Desktop XFCE** e pannello in stile Ubuntu | su un PC con poca RAM (GNOME è più pesante), se preferisci XFCE, o su Xubuntu e Mint XFCE (solo pannello e tema) | `./setup.sh --section desktop` |
| **Browser**: Chrome, Firefox `.deb` di Mozilla, Edge | Ubuntu: Firefox snap → deb, Chrome per gli account Google ed estensioni | `./setup.sh --section browser` |
| **Programmi** a gruppi con una lista da spuntare: Docker, Python, VS Code, PostgreSQL e pgAdmin, Azure CLI e kubectl, ufficio, Discord, Bruno o Postman | secondo il lavoro | `./setup.sh --section programs` |
| **Copilot CLI** | se usi GitHub Copilot | `./setup.sh --section agents --ask`, oppure `npm install -g @github/copilot` |
| **Desktop remoto** (server) | XFCE minimo e Chrome su VNC, solo dal tunnel ssh, acceso quando serve | `./setup.sh --section remote-desktop` |

Gli strumenti privati si clonano con l'accesso a GitHub di chi li può leggere (`gh auth login`, poi
`gh repo clone andrea-barbato/<nome>`), accanto ad `agents-pc-setup`, e si installano con il loro
`install.sh`.

## Cambiare profilo o scelte

Rilanciando il setup le risposte nuove prendono il posto di quelle di prima:

- **profilo**: `./setup.sh --profile entrambi` (o `remoto`, `postazione`). Il setup richiede, con le proposte
  del profilo nuovo, le risposte che dipendevano da quello vecchio (sezioni `protections` e `agents`,
  sessione tmux all'avvio); il resto delle domande del profilo nuovo arriva da sé. Il ruolo si cambia con
  `--role pc|server`;
- **una scelta**: `./setup.sh --ask` (richiede tutto, la risposta di prima è la proposta) oppure
  `./setup.sh --section NOME --ask`.

**Il setup non disinstalla mai niente.** Se una risposta passa da sì a no, smette solo di installare quella
cosa e ti rimanda qui.

## Togliere qualcosa

Prima metti la scelta a "no" (`./setup.sh --section NOME --ask`, o a mano in
`~/.config/agents-pc-setup/scelte`), così il setup non la rimette; `update.sh` aggiorna solo quello che trova.
Poi, su Ubuntu:

| Cosa | Comando |
|---|---|
| zram, earlyoom, sysctl della memoria | `sudo apt purge earlyoom systemd-zram-generator && sudo rm /etc/systemd/zram-generator.conf /etc/sysctl.d/90-memory-pressure.conf /usr/local/bin/earlyoom-notify && sudo sysctl --system`, poi riavvia |
| Tetto di memoria di Claude Code e memguard | togli le chiavi `env.CLAUDE_CODE_TOOL_MEMORY_*` e l'hook memguard da `~/.claude/settings.json` (o rimetti un `settings.json.bak-*`), `rm ~/.claude/hooks/memguard.sh`, togli il blocco `memguard` da `~/.codex/AGENTS.md` |
| Cartelle private | togli l'hook da `~/.claude/settings.json`, `rm ~/.claude/hooks/private-dirs.py`, togli il blocco `private-dirs` da `~/.claude/CLAUDE.md` |
| tmux all'avvio | togli il blocco `tmux autostart` dal `~/.bashrc`; `systemctl --user disable tmux-ufficio.service`; `rm ~/.config/autostart/tmux-ufficio-terminal.desktop` |
| ssh solo a chiave | `sudo rm /etc/ssh/sshd_config.d/05-agents-pc-setup.conf && sudo systemctl reload ssh` |
| Protezioni dell'accesso remoto, niente sospensione | i comandi in testa a `tools/remote-protections.sh` (ROLLBACK) |
| Client Twingate / Tailscale | `sudo apt purge twingate` / `sudo apt purge tailscale && sudo rm -f /etc/systemd/system/tailscale-down-at-boot.service` |
| Connector Twingate | `docker rm -f twingate-<nome>` e `systemctl --user disable --now twingate-connector-watchdog.timer` |
| Icone dei PC remoti | `rm ~/.local/bin/remote-pcs ~/.local/share/applications/remote-pcs*.desktop` (macOS: `rm ~/.local/bin/remote-pcs` e le `*.app` di remote-pcs in `~/Applications` — ognuna ha `Contents/Resources/remote-pcs.id`) |
| Claude Code | `rm -f ~/.local/bin/claude && rm -rf ~/.local/share/claude` |
| Codex, Copilot CLI, Functions Core Tools | `npm uninstall -g @openai/codex` · `@github/copilot` · `azure-functions-core-tools` |
| Sandbox di agy | `sudo rm /etc/sysctl.d/60-agy-userns.conf && sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=1` |
| Uno strumento `agents-*` | il suo README; codex-autoresume: `systemctl --user disable --now codex-autoresume.service`; poi la cartella del repository |
| Programmi apt | `sudo apt purge <pacchetto>`: `docker-ce`, `code`, `postgresql-client`, `pgadmin4-desktop`, `azure-cli`, `kubectl`, `microsoft-edge-stable`, `google-chrome-stable`, `libreoffice*`, `vlc`, `copyq`, `timeshift`, `remmina` |
| App Flathub | `flatpak uninstall com.discordapp.Discord` (Bruno: `com.usebruno.Bruno`, Postman: `com.getpostman.Postman`, OnlyOffice: `org.onlyoffice.desktopeditors`) |
| Desktop XFCE | `sudo apt purge xfce4 xfce4-goodies` (solo se non è il desktop della tua distribuzione); il pannello di prima è in `~/.config/xfce4/backup-pannello-*` |

Sul Mac: `brew uninstall <formula>` o `brew uninstall --cask <app>`; la sessione tmux all'accesso:
`launchctl bootout gui/$(id -u)/com.agents-pc-setup.tmux-ufficio` e il file in `~/Library/LaunchAgents`;
ssh solo a chiave: `sudo rm /etc/ssh/sshd_config.d/100-agents-pc-setup.conf`.
