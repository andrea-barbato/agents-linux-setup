# agents-pc-setup

[Italiano](README.md) · English

Sets up an Ubuntu PC (22.04, 24.04, 26.04) or a derivative (Xubuntu, Linux Mint 21/22): updates and
basic tools, an Ubuntu-style XFCE desktop, browsers, tmux, protection against running out of memory,
remote access with ssh, Twingate or Tailscale, terminal agents (Claude Code, Codex, agy, Copilot CLI)
and everyday programs. Every step asks first whether to do it, the answers are saved, and you can run
it again whenever you want: whatever is already in place is left untouched.

This is the **public** layer: no PC names, users, addresses, tokens or work configurations. Those live
in a separate private layer (see [below](#private-layer)).

## Quick start

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/andrea-barbato/agents-pc-setup.git
cd agents-pc-setup && ./setup.sh
```

At the end: a summary, things to do by hand (reboot, log in again), guided sign-ins (`./login.sh`) and,
if there is one, the private layer. Check at any time: `./verify.sh`. Updates: `./update.sh`.

All the steps, in the right order (BIOS, installation, sign-ins, Twingate, check), are in the
**[guide](docs/GUIDA.en.md)**.

## Mac

macOS has its own setup, `mac/setup.sh`, with three profiles: **remoto** (the Mac works and you reach it
from the other PCs: tmux, agents with the global rules, key-only ssh, no sleep on the charger, personal
tools), **postazione** (from the Mac you open the other PCs: ssh key, WireGuard/Tailscale/Twingate, kitty)
and **entrambi** (both).

```bash
xcode-select --install          # only if git is not there yet
git clone https://github.com/andrea-barbato/agents-pc-setup.git
cd agents-pc-setup && ./mac/setup.sh --profile entrambi
```

It installs Homebrew if missing, asks the language and saves the answers in `~/.config/agents-pc-setup/scelte`.
Updating, with no questions and only what is there: `./mac/update.sh` (Homebrew, Codex, Claude Code, agy,
the cloned `agents-*` tools, tmux and global rules; macOS updates are only listed).

## What to install: ask an agent

The advice is to open an agent (Claude Code, Codex or agy) right in this folder and ask it what to
install on your PC:

```bash
cd agents-pc-setup && claude      # or codex, or agy
```

> What should I install on this PC? I use it for …

The agent reads [`AGENTS.md`](AGENTS.md) and the **[what to install](docs/STRUMENTI.en.md)** guide:
profiles, what the installation already has and the tools to add depending on the needs (memory
protections, agents-test-queue, agents-mailbox, agents-chat-port, agents-app-bridge, XFCE desktop,
programs). On a new PC with no agent yet, run the setup first (the `remoto` profile installs the
agents), then ask.

## Language

At the start `setup.sh` asks for the language (English / Italiano) and remembers it: `login.sh`,
`verify.sh`, `update.sh` and the installed tools use the same one. To change it: `--lang en` or
`--lang it` (for example `./setup.sh --lang en`).

## Profiles

On the first run (or with `--profile`) the setup asks the **profile** of the PC; the sections of the
profile start with the answer yes, the others are **extras** and start with no (an answer already saved
wins).

| Profile | The PC… | Base sections |
|---|---|---|
| `remoto` | works and is reached from the other PCs | base, terminal (session at boot), protections, remote-access (key-only ssh, a way in: the router's VPN such as WireGuard on a FRITZ!Box, Twingate connector or Tailscale; no sleep), agents (Claude Code, Codex, agy, global rules, personal tools) |
| `postazione` | opens the other PCs | base, terminal (configuration only), remote-access (Twingate/Tailscale clients, NetworkManager's WireGuard, ssh key, remote PC icons), agents (only Claude Code proposed, to ask it for help) |
| `entrambi` | both | the two lists together |

Extras for everybody: desktop (XFCE, useful with little RAM or if you like it), browser, programs,
remote-desktop. What to add and when: **[what to install](docs/STRUMENTI.en.md)**.

## Roles

| Role | PC | What changes |
|---|---|---|
| `pc` | laptop or desktop you sit in front of, with sudo | XFCE desktop, browsers, graphical programs, Remmina, icons for remote PCs |
| `server` | headless, reached through Twingate | terminal tools only; on request, a remote desktop that stays off until needed |

The role is chosen on the first run (`pc` if the PC boots into a graphical session) or with
`--role pc|server`. A `server` can also be **without sudo**: the setup does the part in the home
directory and prints, all together, the commands to send to whoever administers the PC.

## Sections

| Section | Roles | What it does |
|---|---|---|
| `base` | pc, server | updates (stays on the same release), git, curl, jq, build-essential, tmux, btop, ..., snap removed if you want (Firefox moves to the Mozilla .deb with its profile) and blocked in apt, GitHub CLI from GitHub's repository, HWE kernel on request |
| `desktop` | pc | XFCE alongside the existing desktop (on Xubuntu and Mint XFCE only what's missing), Ubuntu-style panel and theme with a copy of the previous one, `~/.xsessionrc` for X11 sessions after GNOME |
| `browser` | pc | Google Chrome (Google's repository); Firefox `.deb` from Mozilla's repository, or snap if you kept it; Microsoft Edge on request (default: no) |
| `terminal` | pc, server | tmux: mouse, copy to the clipboard, chat name above each pane, save and restore, session at boot ([guide](docs/tmux.en.md)) |
| `protections` | pc, server | zram (as big as the RAM, at most 8 GB) + earlyoom + sysctl, swap on HDD removed; memory cap for each Claude Code session and a hook that stops heavy tests; private folders on request; NVIDIA driver if needed |
| `remote-access` | pc, server | key-only ssh, Twingate client, safeguards (never killed for lack of memory, reboot after a kernel crash), no suspend on AC power on request, Twingate connector in Docker on request, Tailscale on request; on the pc, icons for remote PCs ([guide](docs/remote-pcs.en.md)) |
| `agents` | pc, server | Claude Code, Codex, agy, Copilot CLI; Claude Code chats never deleted, status line; on request, the agent tools from GitHub (default answer: no). At the end of setup (and on every `update.sh`) `tools/agent-rules.sh` writes three short rules for all agents into `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`: scripts, commands and agent files in English; sudo only in a tmux window where you type the password; every pull request an agent opens ends with its provenance (toolchain, model and effort, PC, date, chat and the command to resume it; on public repos only toolchain, model, date, chat id and the resume command, without the path) |
| `programs` | pc, server | Node with nvm always; in groups, each with a list to tick: development (Docker, Python, VS Code), PostgreSQL (psql, pgAdmin), Azure and Kubernetes (Azure CLI, Functions Core Tools, kubectl), office and media (suite, VLC, CopyQ, Timeshift), Discord, Bruno or Postman. On a light PC (8 GB or less, or an HDD) VS Code and the Flathub apps start unticked |
| `remote-desktop` | server | minimal XFCE + Chrome over VNC (127.0.0.1 only, with an ssh tunnel), `remote-desktop on/off/status` command, skill for the agents |

Where the programs come from: from their makers' official repositories, with the key in
`/etc/apt/keyrings` (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin,
Twingate, Tailscale); from Ubuntu (LibreOffice, VLC, CopyQ, Timeshift, Remmina, TigerVNC, whiptail,
xclip); from Flathub (Discord, Bruno, Postman, OnlyOffice); from the official installers, into the home
directory (Claude Code, agy); the official kitty, a pinned version checked with sha256, in
`~/.local/kitty.app`; from npm with nvm's Node (Codex, Copilot CLI, Azure Functions Core Tools).

### Remote access: Tailscale and remote PCs

- **At boot** only what makes this PC reachable starts: ssh, the Twingate connector (with Docker) and
  Tailscale if you choose to keep it reachable. The way out to the other PCs (Twingate client,
  Tailscale otherwise) turns on when you open a remote PC, and the login, if needed, comes then.
- **Tailscale** (on request, default answer: no): an alternative to Twingate, handy between your own
  PCs. Install it on both, sign in with `./login.sh tailscale` and they find each other by name: no
  ports opened on the router, and it works without a public IP.
- **Remote PCs** (`remote-pcs`, on the pc, default answer: yes): icons that open a terminal already
  connected to another PC, inside its tmux, with the forwarded ports picked from a menu. They get there
  through Twingate, Tailscale, WireGuard or another NetworkManager VPN, or over a direct network.
  Everything is in the **[remote PCs guide](docs/remote-pcs.en.md)**.

## Options

```bash
./setup.sh                      # all the sections for the role
./setup.sh --section NAME       # only that section (can be repeated)
./setup.sh --ask                # asks again even for the choices already saved (and the language)
./setup.sh --defaults           # no questions: saved choices or the defaults
./setup.sh --profile remoto     # profile without the question: remoto, postazione or entrambi
./setup.sh --role server        # role without the question
./setup.sh --no-sudo            # only the part in the home directory
./setup.sh --lang it            # language of the messages, en or it (it is saved)
./setup.sh --list               # sections and saved choices
```

The choices are in `~/.config/agents-pc-setup/scelte` (one `chiave=valore`, i.e. key=value, line
each): you can also delete them by hand. Each section can also be run on its own:
`./sections/04-terminal.sh`.

Running it again, the new answers replace the old ones (the profile too: `--profile`). The setup **never
uninstalls anything**: to remove something there are the commands in
[what to install → Removing something](docs/STRUMENTI.en.md#removing-something).

## Private layer

Whatever is yours alone (PC names, `~/.ssh/config`, pgAdmin servers, PWA launchers, work projects) goes
in a separate private repository. Two hooks:

- **`~/.config/agents-pc-setup/after.sh`**: if it exists, `setup.sh` runs it at the end of a full
  run, only if it's yours and nobody else can modify it. It receives `LINUX_SETUP_DIR`,
  `LINUX_SETUP_ROLE` (`pc`/`server`), `LINUX_SETUP_SUDO` (`1`/`0`) and `LINUX_SETUP_BASE` (for
  example `noble`). It's usually one line that runs the private repository's script.
- **`~/.config/agents-pc-setup/launchers.txt`**: extra icons in the XFCE panel, same format as
  `desktop/xfce/launchers.txt` (`.desktop` file names or full paths).

The agent tools of the `agents` section (Telegram/Discord bridge, Claude account switching, automatic
Codex resume, chatport, chat search) come from the repositories of the `andrea-barbato` GitHub account,
only if you answer yes (the default answer is no). A different account: `GITHUB_OWNER=account
./setup.sh`; a different list: `PERSONAL_TOOLS="repo1 repo2"`.

## Documentation

- **[docs/STRUMENTI.en.md](docs/STRUMENTI.en.md)**: what to install, depending on the needs.
- **[docs/GUIDA.en.md](docs/GUIDA.en.md)**: how it works, procedure for a new PC, servers without sudo,
  daily use, troubleshooting, the system files it writes.
- **[docs/tmux.en.md](docs/tmux.en.md)**: tmux quick guide.
- **[docs/remote-pcs.en.md](docs/remote-pcs.en.md)**: icons for remote PCs, forwarded ports, Tailscale
  and VPNs.

## License

[MIT](LICENSE).
