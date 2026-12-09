# agents-linux-setup

[Italiano](README.md) · English

Sets up an Ubuntu PC (22.04, 24.04, 26.04) or a derivative (Xubuntu, Linux Mint 21/22): updates and
basic tools, an Ubuntu-style XFCE desktop, browsers, tmux, protection against running out of memory,
remote access with ssh and Twingate, terminal agents (Claude Code, Codex, agy, Copilot CLI) and everyday
programs. Every step asks first whether to do it, the answers are saved, and you can run it again
whenever you want: whatever is already in place is left untouched.

This is the **public** layer: no PC names, users, addresses, tokens or work configurations. Those live
in a separate private layer (see [below](#private-layer)).

## Quick start

```bash
sudo apt update && sudo apt install -y git gh
gh auth login --web
gh repo clone andrea-barbato/agents-linux-setup ~/coding/andrea-barbato/agents-linux-setup
cd ~/coding/andrea-barbato/agents-linux-setup && ./setup.sh
```

At the end: a summary, things to do by hand (reboot, log in again), guided sign-ins (`./login.sh`) and,
if there is one, the private layer. Check at any time: `./verifica.sh`. Updates: `./aggiorna.sh`.

All the steps, in the right order (BIOS, installation, sign-ins, Twingate, check), are in the
**[guide](docs/GUIDA.md)** (in Italian).

## Roles

| Role | PC | What changes |
|---|---|---|
| `pc` | laptop or desktop you sit in front of, with sudo | XFCE desktop, browsers, graphical programs, Remmina |
| `server` | headless, reached through Twingate | terminal tools only; on request, a remote desktop that stays off until needed |

The role is chosen on the first run (`pc` if the PC boots into a graphical session) or with
`--ruolo pc|server`. A `server` can also be **without sudo**: the setup does the part in the home
directory and prints, all together, the commands to send to whoever administers the PC.

## Sections

| Section | Roles | What it does |
|---|---|---|
| `base` | pc, server | updates (stays on the same release), git, curl, jq, build-essential, tmux, btop, ..., GitHub CLI from GitHub's repository, HWE kernel on request |
| `desktop` | pc | XFCE alongside the existing desktop (on Xubuntu and Mint XFCE only what's missing), Ubuntu-style panel and theme with a copy of the previous one, `~/.xsessionrc` for X11 sessions after GNOME |
| `browser` | pc | Google Chrome (Google's repository); Firefox `.deb` from Mozilla's repository or snap, your choice |
| `terminale` | pc, server | tmux: mouse, copy to the clipboard, chat name above each pane, save and restore, session at boot ([guide](docs/tmux.md), in Italian) |
| `protezioni` | pc, server | zram + earlyoom + sysctl; memory cap for each Claude Code session and a hook that stops heavy tests; private folders on request; NVIDIA driver if needed |
| `accesso-remoto` | pc, server | key-only ssh, Twingate client, safeguards (never killed for lack of memory, reboot after a kernel crash), no suspend on AC power on request, Twingate connector in Docker on request |
| `agenti` | pc, server | Claude Code, Codex, agy, Copilot CLI; Claude Code chats never deleted, status line; on request, the agent tools from GitHub (default answer: no) |
| `programmi` | pc, server | development (Docker, Node with nvm, Python, psql, VS Code), Azure and Kubernetes, office and media, Discord, Bruno or Postman |
| `desktop-remoto` | server | minimal XFCE + Chrome over VNC (127.0.0.1 only, with an ssh tunnel), `desktop-remoto on/off/stato` command, skill for the agents |

Where the programs come from: from their makers' official repositories, with the key in
`/etc/apt/keyrings` (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin,
Twingate); from Ubuntu (LibreOffice, VLC, CopyQ, Timeshift, Remmina, TigerVNC); from Flathub (Discord,
Bruno, Postman, OnlyOffice); from the official installers, into the home directory (Claude Code, agy);
from npm with nvm's Node (Codex, Copilot CLI, Azure Functions Core Tools).

## Options

```bash
./setup.sh                    # all the sections for the role
./setup.sh --sezione NOME     # only that section (can be repeated)
./setup.sh --chiedi           # asks again even for the choices already saved
./setup.sh --predefinite      # no questions: saved choices or the defaults
./setup.sh --ruolo server     # role without the question
./setup.sh --senza-sudo       # only the part in the home directory
./setup.sh --elenco           # sections and saved choices
```

The choices are in `~/.config/agents-linux-setup/scelte` (one `chiave=valore`, i.e. key=value, line
each): you can also delete them by hand. Each section can also be run on its own:
`./sezioni/04-terminale.sh`.

## Private layer

Whatever is yours alone (PC names, `~/.ssh/config`, pgAdmin servers, PWA launchers, work projects) goes
in a separate private repository. Two hooks:

- **`~/.config/agents-linux-setup/dopo.sh`**: if it exists, `setup.sh` runs it at the end of a full
  run, only if it's yours and nobody else can modify it. It receives `LINUX_SETUP_DIR`,
  `LINUX_SETUP_RUOLO` (`pc`/`server`), `LINUX_SETUP_SUDO` (`1`/`0`) and `LINUX_SETUP_BASE` (for
  example `noble`). It's usually one line that runs the private repository's script.
- **`~/.config/agents-linux-setup/lanciatori.txt`**: extra icons in the XFCE panel, same format as
  `desktop/xfce/lanciatori.txt` (`.desktop` file names or full paths).

The agent tools of the `agenti` section (Telegram/Discord bridge, Claude account switching, automatic
Codex resume, chatport, chat search) come from the repositories of the `andrea-barbato` GitHub account,
only if you answer yes (the default answer is no). A different account: `GITHUB_PROPRIETARIO=account
./setup.sh`; a different list: `STRUMENTI_PERSONALI_LISTA="repo1 repo2"`.

## Documentation

- **[docs/GUIDA.md](docs/GUIDA.md)**: how it works, procedure for a new PC, servers without sudo,
  daily use, troubleshooting, the system files it writes.
- **[docs/tmux.md](docs/tmux.md)**: tmux quick guide.

## License

[MIT](LICENSE).
