# What to install

[Italiano](STRUMENTI.md) · English

A guide to choose. The easiest way is to have an agent read it: open Claude Code, Codex or agy in the
`agents-pc-setup` folder and ask it what to install on this PC (it reads this page and the repository's
`AGENTS.md`).

## The profiles

| Profile | The PC… | What it installs |
|---|---|---|
| **remoto** | works and is reached from the other PCs | tmux with the session at boot, key-only ssh, no sleep, a way in, the agents with the global rules, the basic agent tools |
| **postazione** | opens the other PCs | ssh key, network client (WireGuard, Tailscale, Twingate), the remote PC icons, a comfortable terminal |
| **entrambi** | both | the two lists together |

It is chosen on the first run: `./setup.sh --profile …` on Ubuntu, `./mac/setup.sh --profile …` on the Mac.
On Ubuntu the sections outside the profile are extras: asked with the answer no.

## Already in the installation

| What | What for | Profile |
|---|---|---|
| **tmux** | the agents stay alive when you close the terminal; from remote you find the same layout; saved every 15 minutes and restored after a reboot ([guide](tmux.en.md)) | remoto (with the session at boot), postazione (configuration only) |
| **Claude Code, Codex, agy** | the agents: you pick none, one or more | remoto (all three proposed), postazione (Claude Code proposed, to ask it for help) |
| **global rules** (`tools/agent-rules.sh`) | in `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`: scripts and agent files in English, sudo only in a tmux window, provenance at the end of pull requests | remoto |
| **claude-account** ([agents-account-switcher](https://github.com/andrea-barbato/agents-account-switcher)) | several Claude Code subscriptions on the same PC, with the same history and configuration | remoto, with Claude |
| **chat search** ([agents-chat-search](https://github.com/andrea-barbato/agents-chat-search)) | searches and reads the Claude Code, Codex, Copilot and agy chats from the terminal; the provenance rule uses it to find the chat | remoto |
| **Telegram/Discord bridge** (agents-telegram-discord-bridge, private) | talk to the agent sessions from the phone; needs tmux | remoto |
| **codex-autoresume** ([agents-codex-autoresume](https://github.com/andrea-barbato/agents-codex-autoresume)) | resumes Codex sessions by itself when the usage limit resets | remoto, with Codex |
| **key-only ssh, no sleep** | the PC stays reachable and awake on mains power | remoto |
| **way in** | the router's VPN (e.g. WireGuard on a FRITZ!Box: nothing on the PC, only ssh and a fixed address), Twingate connector or Tailscale | remoto |
| **ssh key, WireGuard/Tailscale/Twingate** | getting into the other PCs | postazione |
| **Remote PCs** (`remote-pcs`, with kitty) | one icon per PC: opens a terminal already in its tmux, with the forwarded ports ([guide](remote-pcs.en.md)). On Ubuntu `.desktop` icons; on macOS `.app` icons in `~/Applications` | postazione |

## Add if you need it

| What | When | How |
|---|---|---|
| **Memory protections**: zram, earlyoom, memory cap per Claude Code session, hook that stops heavy tests | on the PC where the agents run tests, above all with little RAM. Not needed on the postazione | Ubuntu: `./setup.sh --section protections`, or `tools/system-memory.sh` (zram, earlyoom, sysctl; sudo) and `tools/agent-memory.sh` (cap and hook, no sudo). Not on the Mac |
| **agents-test-queue** (private) | the agents work on a server or a weak PC: the heavy suites run on a stronger PC, which fetches them over ssh and runs them in an isolated Docker | Python 3 and git on the server, Docker on the PC that runs them; see its README |
| **agents-mailbox** (private) | several agents on the same Linux account passing messages (agents-test-queue uses it for "result ready") | Bash, GNU coreutils, flock; Linux only |
| **agents-chat-port** (private) | move a Claude Code or Codex chat to another computer, cut it at an earlier point or convert it between agents | `./install.sh` in the repository (Python 3, Linux or macOS) |
| **agents-app-bridge** (private) | let your own apps talk to a running Claude Code or Codex session through a small local HTTP API | `./install.sh` (Go 1.26 to build it; Linux, macOS not tested yet) |
| **XFCE desktop** and Ubuntu-style panel | on a PC with little RAM (GNOME is heavier), if you prefer XFCE, or on Xubuntu and Mint XFCE (panel and theme only) | `./setup.sh --section desktop` |
| **Browsers**: Chrome, Mozilla's Firefox `.deb`, Edge | Ubuntu: Firefox snap → deb, Chrome for Google accounts and extensions | `./setup.sh --section browser` |
| **Programs** in groups with a list to tick: Docker, Python, VS Code, PostgreSQL and pgAdmin, Azure CLI and kubectl, office, Discord, Bruno or Postman | depending on the work | `./setup.sh --section programs` |
| **Copilot CLI** | if you use GitHub Copilot | `./setup.sh --section agents --ask`, or `npm install -g @github/copilot` |
| **Remote desktop** (server) | minimal XFCE and Chrome over VNC, through the ssh tunnel only, on when needed | `./setup.sh --section remote-desktop` |

The private tools are cloned with the GitHub login of someone who can read them (`gh auth login`, then
`gh repo clone andrea-barbato/<name>`), next to `agents-pc-setup`, and installed with their `install.sh`.

## Changing profile or choices

Running the setup again, the new answers replace the old ones:

- **profile**: `./setup.sh --profile entrambi` (or `remoto`, `postazione`). The setup asks again, with the
  defaults of the new profile, the answers that came from the old one (sections `protections` and
  `agents`, tmux session at boot); the other questions of the new profile come by themselves. The role
  changes with `--role pc|server`;
- **one choice**: `./setup.sh --ask` (asks everything, the previous answer is the default) or
  `./setup.sh --section NAME --ask`.

**The setup never uninstalls anything.** When an answer goes from yes to no, it only stops installing that
thing and points you here.

## Removing something

First set the choice to "no" (`./setup.sh --section NAME --ask`, or by hand in
`~/.config/agents-pc-setup/scelte`), so the setup does not put it back; `update.sh` updates only what it
finds. Then, on Ubuntu:

| What | Command |
|---|---|
| zram, earlyoom, memory sysctls | `sudo apt purge earlyoom systemd-zram-generator && sudo rm /etc/systemd/zram-generator.conf /etc/sysctl.d/90-memory-pressure.conf /usr/local/bin/earlyoom-notify && sudo sysctl --system`, then reboot |
| Claude Code memory cap and memguard | remove the `env.CLAUDE_CODE_TOOL_MEMORY_*` keys and the memguard hook from `~/.claude/settings.json` (or put back a `settings.json.bak-*`), `rm ~/.claude/hooks/memguard.sh`, remove the `memguard` block from `~/.codex/AGENTS.md` |
| Private folders | remove the hook from `~/.claude/settings.json`, `rm ~/.claude/hooks/private-dirs.py`, remove the `private-dirs` block from `~/.claude/CLAUDE.md` |
| tmux at boot | remove the `tmux autostart` block from `~/.bashrc`; `systemctl --user disable tmux-ufficio.service`; `rm ~/.config/autostart/tmux-ufficio-terminal.desktop` |
| Key-only ssh | `sudo rm /etc/ssh/sshd_config.d/05-agents-pc-setup.conf && sudo systemctl reload ssh` |
| Remote access protections, no sleep | the commands at the top of `tools/remote-protections.sh` (ROLLBACK) |
| Twingate / Tailscale client | `sudo apt purge twingate` / `sudo apt purge tailscale && sudo rm -f /etc/systemd/system/tailscale-down-at-boot.service` |
| Twingate connector | `docker rm -f twingate-<name>` and `systemctl --user disable --now twingate-connector-watchdog.timer` |
| Remote PC icons | `rm ~/.local/bin/remote-pcs ~/.local/share/applications/remote-pcs*.desktop` (macOS: `rm ~/.local/bin/remote-pcs` and the `*.app` of remote-pcs in `~/Applications` — each has `Contents/Resources/remote-pcs.id`) |
| Claude Code | `rm -f ~/.local/bin/claude && rm -rf ~/.local/share/claude` |
| Codex, Copilot CLI, Functions Core Tools | `npm uninstall -g @openai/codex` · `@github/copilot` · `azure-functions-core-tools` |
| agy sandbox | `sudo rm /etc/sysctl.d/60-agy-userns.conf && sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=1` |
| An `agents-*` tool | its README; codex-autoresume: `systemctl --user disable --now codex-autoresume.service`; then the repository folder |
| apt programs | `sudo apt purge <package>`: `docker-ce`, `code`, `postgresql-client`, `pgadmin4-desktop`, `azure-cli`, `kubectl`, `microsoft-edge-stable`, `google-chrome-stable`, `libreoffice*`, `vlc`, `copyq`, `timeshift`, `remmina` |
| Flathub apps | `flatpak uninstall com.discordapp.Discord` (Bruno: `com.usebruno.Bruno`, Postman: `com.getpostman.Postman`, OnlyOffice: `org.onlyoffice.desktopeditors`) |
| XFCE desktop | `sudo apt purge xfce4 xfce4-goodies` (only if it is not your distribution's desktop); the previous panel is in `~/.config/xfce4/backup-pannello-*` |

On the Mac: `brew uninstall <formula>` or `brew uninstall --cask <app>`; the tmux session at login:
`launchctl bootout gui/$(id -u)/com.agents-pc-setup.tmux-ufficio` and its file in `~/Library/LaunchAgents`;
key-only ssh: `sudo rm /etc/ssh/sshd_config.d/100-agents-pc-setup.conf`.
