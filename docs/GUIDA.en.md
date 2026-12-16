# Guide: setting up an Ubuntu PC to use remotely too

[Italiano](GUIDA.md) · English

## Contents

1. [How it works](#1-how-it-works)
2. [What's in the repository](#2-whats-in-the-repository)
3. [Setting up a new PC](#3-setting-up-a-new-pc)
4. [Servers without sudo](#4-servers-without-sudo)
5. [Daily use](#5-daily-use)
6. [Troubleshooting](#6-troubleshooting)
7. [Quick reference](#7-quick-reference)

## 1. How it works

**Two layers.** This repository is the **public** layer: everything that applies to any PC (programs,
safeguards, tmux, remote access, terminal agents). The **private** layer (a separate repository of
yours) adds the rest: PC names, ssh and work database configurations, panel launchers that point to
your own things. It hooks in through `~/.config/agents-linux-setup/after.sh`, which `setup.sh` runs at
the end (see the [README](../README.en.md#private-layer)).

**Two roles.**

- `pc`: laptop or desktop you sit in front of, with sudo and the XFCE desktop.
- `server`: headless, reached remotely through Twingate. It also works **without sudo**: it does the
  part in the home directory and prints the commands to send to whoever administers the PC.

**Questions only once.** Each section asks first whether to do it, and every choice is kept in
`~/.config/agents-linux-setup/scelte` (`chiave=valore`, i.e. key=value, lines). Running `./setup.sh`
again asks nothing new and leaves alone whatever is already in place; `--ask` asks everything again.

**Two languages.** At the start `setup.sh` asks for the language (English / Italiano) and remembers it:
`login.sh`, `verify.sh`, `update.sh` and the installed tools use the same one. `--lang en` or
`--lang it` changes it.

**Remote access**, when a PC has to be reachable from outside:

```
 Your device (Twingate client + ssh terminal)
        │  1. ssh to "my-pc.internal" (alias of the Twingate resource)
        ▼
 Twingate cloud ── checks user and access ─────────┐
        │                                          │
        ▼  2. the traffic reaches the connector    │
 Twingate connector (Docker container "twingate-*", on this PC or on another one in the same network)
        │  3. the connector opens port 22 on 172.17.0.1 (= the PC, as seen from inside Docker)
        ▼
 PC: sshd (keys only) ──► bash ──► tmux, session "ufficio" (Claude Code, Codex, ...)
        └─ on request: remote desktop over VNC, on 127.0.0.1 only, through an ssh tunnel
```

- The connector connects out to the internet by itself: it works on any network, without opening ports
  on the router.
- With the connector on the same PC, the Twingate resource points to `172.17.0.1` with an **alias**: the
  address never changes (Docker is pinned to `172.17.0.1`), the alias is what tells the PCs apart.
- Everything starts by itself at boot, even without logging in: Docker and the connector, ssh, the tmux
  session with the saved layout.
- The safeguards keep you from losing access: the connector, Docker, the network and ssh are never
  killed when memory runs out; the connector is restarted if it gets stuck; on AC power the PC does not
  suspend (if you choose so); after a kernel crash it reboots by itself.

**Tailscale**, as an alternative to Twingate (on request, default answer: no): handy between your own
PCs. Install it on both, sign in, and they find each other by name; no ports opened on the router, and
it works without a public IP. See [step F](#f-alternatively-tailscale).

**Remote PCs** (on the `pc`): icons that open a terminal already connected to another PC, inside its
tmux, with the forwarded ports picked from a menu. Guide: [remote-pcs.en.md](remote-pcs.en.md).

## 2. What's in the repository

| Path | What it does |
|---|---|
| `setup.sh` | The setup: asks for the language, detects distribution and role, then the sections, the summary, the guided sign-ins and `after.sh`. |
| `sections/01-base.sh` | Updates, basic tools, snap removed if you want and blocked in apt (Firefox first moves to the Mozilla .deb), GitHub CLI from GitHub's repository, HWE kernel on request. |
| `sections/02-desktop.sh` | (pc) XFCE with an Ubuntu-style panel and theme, `~/.xsessionrc` for X11 sessions after GNOME. |
| `sections/03-browser.sh` | (pc) Google Chrome; Firefox from Mozilla's repository, or snap if you kept it. |
| `sections/04-terminal.sh` | tmux (see [tmux.en.md](tmux.en.md)). |
| `sections/05-protections.sh` | Running out of memory (zram, earlyoom, sysctl), safeguards for the agents, private folders, NVIDIA driver. |
| `sections/06-remote-access.sh` | Key-only ssh, Twingate client, safeguards, no suspend, connector, Tailscale, Remmina and remote PCs (pc). |
| `sections/07-agents.sh` | Claude Code, Codex, agy, Copilot CLI, Claude Code settings, personal tools. |
| `sections/08-programs.sh` | Development, PostgreSQL, Azure and Kubernetes, office and media, Discord, API clients: one question per group and a list to tick (`programmi.<group>.<item>` in the choices). |
| `sections/09-remote-desktop.sh` | (server) lightweight desktop over VNC, off until needed, and the skill for the agents. |
| `login.sh` | Guided sign-ins (GitHub, git, ssh, agents, Twingate, Tailscale, bridge, ...); `--list` only shows the status. |
| `verify.sh` | Read-only check, section by section (✅ ⚠️ ❌); `./verify.sh remote-access` only that one. |
| `update.sh` | Updates the system, agents, tools and configuration. |
| `lib/common.sh` | Shared functions (language, questions, apt, repositories, Flathub, nvm). |
| `tools/` | Scripts the sections use and that can be run on their own (almost all have `--check`). |
| `desktop/xfce/` | XFCE panel: `install.sh`, `launchers.txt`, the `~/.xsessionrc` block. |
| `skills/remote-desktop/` | Skill for Claude Code and Codex: when to turn on the remote desktop, and to turn it off afterwards. |

Each section can also be run on its own: `./sections/05-protections.sh` (same options as `setup.sh`),
or `./setup.sh --section protections`.

## 3. Setting up a new PC

Run the commands in a **real terminal** on the PC (or over ssh): sudo has to be able to ask for the
password.

### A. Before installing

- **BIOS/UEFI**, for a PC to reach remotely: "Restore on AC Power Loss" → "Power On" (after a blackout
  it turns itself back on).
- **Network**: for a desktop used remotely, a cable is better.
- **Disk encryption**: on a PC to reach remotely, **no**. At every boot (even after an automatic reboot)
  it would stop to ask for the password, and remotely there's nobody to type it.

### B. Installation

Ubuntu 22.04, 24.04 or 26.04, or a derivative: Xubuntu, Linux Mint 21/22. Tick "third-party software for
graphics and Wi-Fi". Debian and LMDE are not supported (the script stops and says so).

### C. First start

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/andrea-barbato/agents-linux-setup.git ~/coding/andrea-barbato/agents-linux-setup
cd ~/coding/andrea-barbato/agents-linux-setup && ./setup.sh
```

`setup.sh` asks for the language (English / Italiano), then shows "Before you start": the supported
distributions and, for a PC to reach remotely, disk encryption and network cable (it checks them by
itself) plus the BIOS reminder. The first time it waits for Enter, so you can stop there. Then the role
(`pc` if the PC boots into a graphical session) and one section at a time. The long sections (apt, Docker, Node) work on their own: the sudo
password stays valid as long as the script is working.

### D. Sign-ins

At the end `setup.sh` offers the guided sign-ins (`./login.sh`, which you can run again whenever you
want). For each one it checks whether it's already done; if not, it explains what it's for and runs the
official command. You type tokens and passwords yourself, in the programs' windows or prompts, never on
the command line. Just one: `./login.sh twingate`, `./login.sh tailscale`, ...

After the sign-ins, if the personal tools were left behind (they need gh signed in), the setup installs
them right away; otherwise: `./setup.sh --section agents`.

### E. Remote access with Twingate

1. **Ask the Twingate admin** for a resource for the PC: address `172.17.0.1` (if the connector is on the
   same PC) and an alias, for example `my-pc.internal`; TCP port 22; access for your user only. If the
   connector is to live on this PC, also a new connector (Docker type) in the right Remote Network.
2. **Connector**: in the `remote-access` section answer yes to the connector. Then `./login.sh twingate`
   (or `twingate-connector create`): it asks for the network and the tokens, hidden while you paste them,
   and passes them to Docker through a temporary file only you can read. The tokens stay only inside the
   container.
3. **ssh key**: from the device you connect from, `ssh-copy-id user@my-pc.internal` (from a pc with
   `remote-pcs`, its icon offers it when you add the PC); then
   `./setup.sh --section remote-access` turns off password login.
4. **Fingerprints of the PC's key**, to compare on the first connection:
   `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`.

### F. Alternatively: Tailscale

1. In the `remote-access` section answer yes to Tailscale, **on both PCs**: it's installed from
   Tailscale's official repository, with the key checked by its fingerprint.
2. `./login.sh tailscale`: it runs `sudo tailscale up --operator=$USER` and you sign in in the browser.
3. The PCs find each other by name: `ssh user@pc-name`. No ports opened on the router, no public IP.
4. For a PC that stays at home, turn off key expiry in the Tailscale admin console: otherwise, after a
   few months it drops out of the network until you sign in again.

ssh key and fingerprints as in points 3 and 4 of step E.

### G. Check

```bash
./verify.sh            # all ✅; the ⚠️ say what's missing and how to fix it
```

## 4. Servers without sudo

With a user who isn't an administrator (or with `--no-sudo`) the setup only does the part in the home
directory: tmux, Node with nvm, agents, gh and kubectl in `~/.local/bin`, memory safeguards for Claude
Code, remote desktop (if Xvnc is already there). At the end it prints, all together, the **commands for
the admin** (`sudo apt install ...`, repositories with their key, `loginctl enable-linger`, ...). Once
the admin has run them, run `./setup.sh` again: the choices are already saved and it only does what was
missing.

## 5. Daily use

- **Update everything**: `./update.sh` (system, agents, personal tools, tmux plugins and configuration).
  It doesn't recreate the Twingate connector: if there's a new image it tells you to run
  `twingate-connector update` (remote access drops for about ten seconds; the job finishes even if you
  start it over ssh through that same connector).
- **tmux**: [tmux.en.md](tmux.en.md).
- **Remote PCs** (pc): the "Remote PCs" icon in the applications menu adds a PC; then a click on the
  PC's icon opens the terminal already connected. Forwarded ports: `Ctrl+Alt+P` in the window.
  Everything is in [remote-pcs.en.md](remote-pcs.en.md).
- **Remote desktop** (server): `remote-desktop on` (or `remote-desktop on --hours 4`), connect the way it
  tells you (ssh tunnel + Remmina), `remote-desktop off` when you're done. It turns itself off anyway
  after 8 hours (or after the ones given with `--hours`).
- **Sign-in status**: `./login.sh --list`.
- **Language**: `./setup.sh --lang en` or `--lang it` (it also applies to the other scripts and the
  tools).

## 6. Troubleshooting

### The PC doesn't show up in Twingate
1. Is the PC on and connected?
2. Connector stuck: `twingate-connector status`. If the last state isn't `Online` or there's
   `access denied`: `docker restart twingate-<name>`. The automatic check does it by itself within 5-10
   minutes (`journalctl --user -u twingate-connector-watchdog`).
3. Container stopped: `docker ps -a | grep twingate` → `docker start <name>`.
4. The connector uses the PC's DNS and gets stuck when that fails: `twingate-connector fix-dns` gives it
   its own DNS (1.1.1.1, 9.9.9.9).

### After a network change I can't connect anymore
The resource must point to `172.17.0.1` with an alias, not to the Wi-Fi IP. Check
`ip -4 addr show docker0`: it must show `172.17.0.1/16` (`tools/remote-protections.sh --docker-bip`
pins it, from Docker's next restart).

### The PC doesn't show up in Tailscale
`tailscale status` on both PCs: they must be listed and online. If a PC dropped out of the network after
a few months, its key expired: `./login.sh tailscale` on that PC, then turn off key expiry in the
Tailscale console.

### A remote PC's icon doesn't connect
The window tells you how it gets there and what to check (`twingate status`, `tailscale status`,
`nmcli connection show --active`). For the details: `ssh -v <pc>`. See
[remote-pcs.en.md](remote-pcs.en.md).

### The PC suspended and doesn't answer
- Lid closed: `tools/remote-protections.sh --check` must report that the PC doesn't suspend.
- Suspend when idle: `./setup.sh --section remote-access` and yes to "Never sleep on mains power?".
- After a blackout: the BIOS setting "Restore on AC Power Loss".
- Kernel crash: it reboots by itself after 20 seconds; the log is in `/var/lib/systemd/pstore`.

### The PC slows down, apps close by themselves
Out of memory: earlyoom closes a process before the PC freezes (notification on the desktop). Status:
`tools/system-memory.sh --check`. Typical causes: whole test suites in parallel, several development
servers running. Claude Code has a cap per session: `tools/agent-memory.sh --check`.

### `gh` says "token invalid" or the browser lost its passwords
The desktop keyring is locked (it happens with automatic login). From any terminal, ssh too:
`unlock-keyring`.

### The browser doesn't open from a tmux pane (`gh auth login`, `az login`)
The pane was born at boot, before the graphical login. The panes pick up the screen and the ssh agent
by themselves before each command; in a pane opened before the update: `source ~/.bashrc`. Otherwise:
`az login --use-device-code`, `gh auth login --web` (code to confirm elsewhere).

### The tmux layout didn't come back after the reboot
`systemctl --user status tmux-ufficio` must be `active (running)`; `Ctrl+b Ctrl+r` restores by hand;
the restore doesn't start if `~/tmux_no_auto_restore` exists.

### Docker doesn't start after a change to `/etc/docker/daemon.json`
`sudo dockerd --validate --config-file /etc/docker/daemon.json`; if it isn't valid, fix it or delete it,
then `sudo systemctl start docker`. Without Docker there's no connector, so no remote access.

### An apt repository fails with "Conflicting values set for option Signed-By"
The same repository is in two files with different keys (for example one written by hand and one by a
program). Keep one: `grep -r <address> /etc/apt/sources.list.d/` and delete the duplicate. The setup
doesn't add a repository it finds already configured.

## 7. Quick reference

### Status commands

```bash
./verify.sh                              # everything
./verify.sh remote-access                # only that section (logins: only the sign-ins)
./login.sh --list                        # sign-ins
tools/system-memory.sh --check           # zram, earlyoom, closed processes
tools/agent-memory.sh --check            # Claude Code cap and hook
tools/remote-protections.sh --check      # remote access (without sudo)
twingate-connector status                # connector
tailscale status                         # Tailscale: the PCs in the network
remote-pcs list                          # remote PCs and forwarded ports
remote-desktop status                    # remote desktop
```

### System files written by the setup

| File | From |
|---|---|
| `/etc/apt/keyrings/*.gpg`, `/etc/apt/sources.list.d/*.list` | added repositories (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin, Twingate, Tailscale) |
| `/etc/apt/preferences.d/mozilla` | Firefox from Mozilla's repository |
| `/etc/systemd/zram-generator.conf`, `/etc/default/earlyoom`, `/etc/sysctl.d/90-memory-pressure.conf`, `/usr/local/bin/earlyoom-notify` | running out of memory |
| `/etc/ssh/sshd_config.d/05-agents-linux-setup.conf` | key-only ssh |
| `/etc/systemd/system/*.service.d/90-remote-access-oom.conf`, `protect-twingate-oom.service` | remote access never killed for lack of memory |
| `/etc/sysctl.d/90-panic-reboot.conf` | reboot after a kernel crash |
| `/etc/systemd/logind.conf.d/90-lid-ac.conf`, `/etc/dconf/db/gdm.d/90-agents-linux-setup-power` | no suspend on AC power |
| `/etc/docker/daemon.json` | Docker pinned to 172.17.0.1 (only if it wasn't there) |
| `/etc/systemd/system/tmux-save-at-shutdown-<user>.service` | saving the tmux layout at shutdown |
| `/etc/sysctl.d/60-agy-userns.conf` | agy sandbox (only if chosen) |
