# Remote PCs: a terminal on another PC, in one click

[Italiano](remote-pcs.md) · English

`remote-pcs` creates icons that open a terminal already connected over ssh to another PC, inside its
tmux, with the forwarded ports picked from a menu. The `remote-access` section installs it on the `pc`
role (default answer: yes), in `~/.local/bin`, together with the official kitty (a pinned version,
checked with sha256, in `~/.local/kitty.app`; on PCs that aren't x86_64, Ubuntu's kitty), whiptail (the
menus) and xclip (the clipboard). `./update.sh` updates it and rewrites the icons and the ssh
configuration.

The PC you reach needs the ssh server (`remote-access` section). If it also has the automatic tmux
session (`terminal` section, see [tmux.en.md](tmux.en.md)), the window opens straight into its tmux.

> This guide describes the Ubuntu version. On **macOS** it's the same tool (same commands, same ssh
> configuration and same ports), but the icons are `.app` bundles and a few details differ: see
> [§7 macOS](#7-macos).

## 1. The icons

- **"Remote PCs"**, in the applications menu: add or remove a PC, forwarded ports, list of the PCs.
  Right click: "Add a PC".
- **One icon per PC**, with the name you choose (for example "Home"): it opens a kitty window connected
  to the PC. In the window:
  - what you copy with the mouse in the PC's tmux reaches the clipboard here;
  - `Ctrl+V` with an image in the clipboard (a screenshot, "Copy image" in the browser, image files
    copied from a folder) copies it to the PC, into `~/.cache/remote-pcs-images/`, and pastes its path:
    Claude Code attaches the image. Without an image the PC gets `Ctrl+V` as usual;
  - pasted text comes out clean: Windows line endings become Linux ones, no trailing spaces;
  - `Ctrl+Alt+P` opens the forwarded ports menu;
  - closing the window only detaches ssh, without asking: the sessions stay in the PC's tmux.

  The windows have the GNOME Terminal colours of Ubuntu; your normal `kitty.conf`, if any, doesn't
  change. Without kitty the icons use the desktop's terminal: no `Ctrl+Alt+P`, no images, and the mouse
  copy stays on the remote PC.
- Each PC is also an **ssh name**: `ssh home` works from any terminal, with the same ports.

## 2. Adding a PC

"Remote PCs" icon → "Add a PC" (or `remote-pcs add`). It asks:

1. **How you get there**: Twingate, Tailscale, WireGuard, another NetworkManager VPN or a direct network
   (see [below](#4-how-to-get-there)).
2. **Address**: name, IP, `user@name`, `name:port` or `ssh://user@name:port`. With Tailscale on, it
   offers the PCs in your Tailscale network.
3. **User** on the PC (yours by default).
4. **Icon name**: it also becomes the ssh name (Home → `home`).
5. **Prefix digit** for the ports (see [below](#3-forwarded-ports)), or none.

Then it tries to connect. The first time ssh asks you to recognise the PC: answer `yes` if the
fingerprint is the PC's. If the PC doesn't know this computer's key yet, it creates one if missing
(`~/.ssh/id_ed25519`, you choose the passphrase) and copies it with `ssh-copy-id`: it asks for the PC's
password once. If the PC only accepts keys, it prints the line to add to the PC's
`~/.ssh/authorized_keys` from a computer that's already allowed in. Finally it offers to pick the ports.

## 3. Forwarded ports

A server on the PC (for example a development server on 9000) opens here, on `localhost`: you use it
from this computer's browser. The ports open only on `localhost` here: whoever is on your network
doesn't see them.

The menu: `Ctrl+Alt+P` in the PC's window, or right click on the icon → "Forwarded ports" (or
`remote-pcs ports PC`).

- **Pick from the ports open on the PC**: it reads the list from the PC, with the program name; space to
  select, enter to confirm.
- **Add a port by hand**: port on the PC and port here.
- **Remove a port**.
- **Prefix digit**.

With the PC's window open, a port you add or remove changes right away, without reconnecting: the
window is ssh's main connection and the requests go through it. When the window closes the ports close
too; next time the saved ones open again. If a port is already taken here when you connect, the window
says so: on that port you'd see this computer, not the PC.

**Number here.** With a prefix digit you can keep several PCs and this computer's own servers open
together:

| Port on the PC | No prefix | With prefix 2 |
|---|---|---|
| 9000 | 9000 | 29000 |
| 5432 | 5432 | 25432 |
| 80 (under 1024) | 10080 | 20080 |
| 10000 and above | same | same |

The digit goes from 1 to 5. Ports under 1024 become +10000 because they can't be opened without root.
When you change the digit, the ports that followed the old one move to the new one.

## 4. How to get there

| Connection | Before ssh | PC address |
|---|---|---|
| `twingate` | if Twingate isn't online, turns it on (`twingate start`) | the Twingate resource's address (for example `home.internal`) |
| `tailscale` | if Tailscale is off, turns it on (`tailscale up`) | the PC's name (MagicDNS) or its `100.x` IP |
| `wireguard` | brings up the chosen NetworkManager WireGuard connection | the PC's IP inside the VPN (for example `10.0.0.2`) or its name |
| `vpn` | brings up another NetworkManager VPN (OpenVPN, the router's, ...) | as above |
| `direct` | nothing | name or IP on the same network (`192.168.1.20`, `home.local`) or a public IP |

If the connection fails, the window tells you what to check (`twingate status`, `tailscale status`,
`nmcli connection show --active`); for the details: `ssh -v home`.

### Which VPN

- **Twingate**: the one used for remote access in the [guide](GUIDA.en.md#e-remote-access-with-twingate).
  The PC must be a resource in your Twingate network.
- **Tailscale**: the simplest between your own PCs. Answer yes to Tailscale in the `remote-access`
  section on both (it's installed from Tailscale's official repository, with the key checked by its
  fingerprint), then `./login.sh tailscale` (it runs `sudo tailscale up --operator=$USER`, you sign in in
  the browser). The PCs find each other by name: no ports opened on the router, and it works without a
  public IP. For a PC that stays at home, turn off key expiry in the Tailscale admin console.
- **WireGuard**: the protocol Tailscale uses underneath. On its own it needs a port opened on the home
  router and an address reachable from outside (a public IP, better with a dynamic DNS name).
- **The router's VPN server**: many home routers have a WireGuard or OpenVPN server built in; you turn
  it on from the router's page and it gives you a configuration file. With the `wireguard` connection,
  `remote-pcs` offers to import the WireGuard `.conf` file into NetworkManager ("Import a WireGuard
  .conf file"): the imported connection comes up when you open the PC, not at every boot. An OpenVPN file
  you import yourself in the network settings, then choose `vpn`.

## 5. Commands

```bash
remote-pcs                         # menu: add or remove a PC, ports, list (the "Remote PCs" icon)
remote-pcs add [ADDRESS]           # adds a PC and its icon; without an address it asks everything
    # --name NAME  --user USER  --port SSH_PORT  --via twingate|tailscale|wireguard|vpn|direct
    # --vpn CONNECTION (NetworkManager's)  --prefix 1-5  --no-test
remote-pcs remove PC               # removes the PC and its icon (the PC itself doesn't change)
remote-pcs list                    # the PCs, how to get there and the ports
remote-pcs connect PC              # what the icons run: brings up the connection, then ssh
remote-pcs ports PC                # ports menu
remote-pcs ports PC list | add PORT_ON_PC [PORT_HERE] | remove PORT_HERE | prefix [1-5]
remote-pcs refresh                 # rewrites ssh, icons and kitty files from the saved list
remote-pcs help
```

For example: `remote-pcs add home.internal --via twingate --name Home`, then
`remote-pcs ports home add 9000`.

## 6. Where the files go

| File | What's in it |
|---|---|
| `~/.ssh/remote-pcs.conf` | one `Host` block per PC, with the ports; `~/.ssh/config` includes it at the top (`Include remote-pcs.conf`, added the first time, with a copy of the previous file next to it). The rest of `~/.ssh/config` isn't touched; if it already has a `Host` with the same name, the `remote-pcs` values win. |
| `~/.config/remote-pcs/` | the list of PCs: one file per PC |
| `~/.local/share/applications/` | the icons: `remote-pcs.desktop` ("Remote PCs") and `remote-pcs-<pc>.desktop` |
| `~/.config/kitty/remote-pcs.conf` (and two `.py` files next to it) | the kitty of the PC windows |
| `~/.local/kitty.app/` | kitty, installed by the setup |
| `~/.cache/remote-pcs-images/`, on the remote PC | the images pasted with `Ctrl+V` (those older than 7 days are deleted) |

The files in `~/.ssh`, the icons and the kitty files are written by `remote-pcs`: to change a PC use its
commands; `remote-pcs refresh` rewrites them from the list.

## 7. macOS

On macOS the tool (`tools/remote-pcs-mac`) is the sibling of the Ubuntu one: **same commands, same
`~/.ssh/remote-pcs.conf`, same ports and same prefix digit**. The `postazione` profile of
`./mac/setup.sh` installs it in `~/.local/bin/remote-pcs`; `./mac/update.sh` updates it and rewrites the
icons and ssh. kitty comes from Homebrew (`brew install --cask kitty`), not from `~/.local/kitty.app`.

What differs from Ubuntu:

- **The icons are `.app` bundles in `~/Applications`**, found from Spotlight (`Cmd+Space`), Launchpad and
  Finder: one **"Remote PCs"** app (the menu) and one per PC, with the name you choose. **Every click
  opens a new window** (windows of the same PC add up, they don't replace each other).
- **Pick an icon**: on `add` you choose an icon from a dozen native macOS icons (coloured iMacs,
  MacBooks, Mac mini server, router); skipping assigns a free one at random. Change it later from the
  "Remote PCs" menu → "Change a PC's icon", or with `remote-pcs icon PC [KEY]` (`remote-pcs icons` lists
  them; `--icon KEY` on `add`).
- **The menus run from the terminal** (no whiptail): you choose by number. `Ctrl+Alt+P` in the PC window
  opens the same ports menu.
- **Connection / VPN**: Tailscale is turned on from its CLI (`tailscale up`); **Twingate and WireGuard on
  macOS are menu-bar apps**, with no CLI, so `remote-pcs` **reminds** you to turn them on but doesn't
  start them. There's no NetworkManager `vpn` connection (that's Linux).
- **ssh keys**: on connect `remote-pcs` loads your key into the ssh-agent using the **macOS Keychain**
  (`ssh-add --apple-use-keychain`): if the passphrase is in the Keychain it loads silently, otherwise it
  asks once in the window and saves it. On the first connection it accepts the host key and, if the PC
  accepts a password, offers `ssh-copy-id`. If the PC is **keys-only** (password off), add the line of
  `~/.ssh/id_ed25519.pub` to its `~/.ssh/authorized_keys` from a computer that's already allowed in.
- **`Ctrl+V` with an image**: takes the image from the Mac's clipboard (a screenshot) and sends it to the
  PC into `~/.cache/remote-pcs-images/`, pasting its path (Claude Code attaches it).
- **The PC's folders in Finder**: `remote-pcs mount <pc>` mounts the PC's home as a volume in
  `~/Remote PCs/<name>` (menu "Remote PCs" → "Open a PC's folders in Finder"); `remote-pcs umount <pc>`
  unmounts it. It uses **sshfs** with **FUSE-T** (a FUSE with no kernel extension: no kext approval, no
  reboot), via the PC's ssh alias. Install it once with `brew tap macos-fuse-t/homebrew-cask && brew
  install fuse-t fuse-t-sshfs`. Drag the mounted folder to the Finder sidebar to keep it handy.

Where the files go (the differences):

| File | What's in it |
|---|---|
| `~/Applications/*.app` | the icons: `Remote PCs.app` (the menu) and one `<Name>.app` per PC; each has `Contents/Resources/remote-pcs.id` (so `refresh` recognises its own without touching other apps) |
| `~/.config/kitty/remote-pcs.conf` + `remote_pcs_paste.py` | the kitty of the PC windows |

`~/.ssh/remote-pcs.conf` and `~/.config/remote-pcs/` are the same as on Ubuntu. To **remove** everything:
`rm ~/.local/bin/remote-pcs` and the `*.app` of remote-pcs in `~/Applications`.
