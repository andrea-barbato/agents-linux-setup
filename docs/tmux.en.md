# tmux: quick guide

[Italiano](tmux.md) · English

The configuration is written by `tools/tmux.sh` (the `terminal` section of `setup.sh`), which you can
run again whenever you want: it installs tmux and the plugins, writes `~/.tmux.conf` (the previous copy
stays next to it) and, if you choose them, the automatic starts. The default session name is `ufficio`
(change it with `TMUX_SESSION=name`).

## 1. What the configuration does

- **Mouse**: click to pick the pane, drag the borders to resize, wheel to scroll.
- **Mouse copy**: dragging selects with tmux (even where Claude Code and Codex capture the mouse); on
  release the text is in the PC's clipboard: paste with `Ctrl+Shift+V` or with the middle click. The
  text comes out clean: without the margin Claude and Codex leave on the left and without trailing
  spaces (code indentation stays). It works with X11 and Wayland, also in panes opened over ssh.
- **Header above each pane**: number (the active one highlighted), chat name (Claude Code and Codex write
  it in the terminal title; in Claude you change it with `/rename name`) or the command, and the folder
  in bold. When zoomed, the same information is in the bottom bar.
- **50000 lines** of scrollback per pane (2000 by default).
- **Save and restore** (tmux-resurrect and tmux-continuum plugins): see section 5.

## 2. Automatic starts (if chosen)

1. **Every terminal opens the session** (`tmux autostart` block at the end of `~/.bashrc`, which runs
   `~/.local/bin/tmux-ufficio`). The first terminal attaches; the others get a **view** of their own
   (see "Several screens"). This also applies to every ssh login.
2. **The session starts at boot**, even without a graphical login, and **restarts by itself if it
   dies**: user service `tmux-ufficio.service` plus "linger" (the user's services start at boot).
3. **At graphical login the terminal opens** already attached to the session
   (`~/.config/autostart/tmux-ufficio-terminal.desktop`).

In the same `~/.bashrc` block, inside tmux, every pane picks up `DISPLAY`, `XAUTHORITY`,
`WAYLAND_DISPLAY` and `SSH_AUTH_SOCK` from the last attached terminal, at every prompt and right before
every command: so even the panes born at boot open the browser (`gh auth login`, `az login`), copy to
the clipboard and use the ssh key unlocked by the desktop.

To remove them: delete the `tmux autostart` block from `~/.bashrc`;
`systemctl --user disable tmux-ufficio.service`; `rm ~/.config/autostart/tmux-ufficio-terminal.desktop`.

## 3. Windows and panes

All shortcuts start with **`Ctrl+b`**, released before the command key.

| Keys | What it does |
|---|---|
| `Ctrl+b %` | splits the pane into two columns |
| `Ctrl+b "` | splits the pane into two rows |
| `Ctrl+b Space` | changes the layout (repeated: side by side, grid, ...) |
| `Ctrl+b arrows` | moves to the neighbouring pane |
| `Ctrl+b z` | zoom: the pane full screen, again to go back to the grid |
| `Ctrl+b c` | new window (it shows up at the bottom, in the bar) |
| `Ctrl+b 0`, `1`, ... | goes to the window with that number |
| `Ctrl+b w` | list of sessions, windows and panes |
| `Ctrl+b !` | the pane becomes a window of its own |
| `Ctrl+b d` | detaches: the session stays alive |

### Copying

- **On the PC**: drag with the mouse; «📋 Copied» shows up at the bottom. For more lines than the visible
  ones, zoom first. Holding **`Shift`** you use the terminal's own selection instead (it crosses the
  neighbouring panes, then `Ctrl+Shift+C`).
- **Remotely (ssh)**: the selection goes to the clipboard of the PC you're connected to and, with the
  OSC 52 code, also to the terminal you connect from: it reaches your clipboard if the program accepts
  it (Windows Terminal, iTerm2, WezTerm, kitty yes; GNOME Terminal no). Otherwise use the program's
  selection, usually `Shift` + drag. On a phone or tablet (for example Termius) use the app's selection.
- **From the remote PC icons** (`remote-pcs`, kitty windows): the selection reaches the clipboard of the
  PC in front of you; `Ctrl+V` with an image in the clipboard sends it to the remote PC (see
  [remote-pcs.en.md](remote-pcs.en.md)).

### Scrolling back

In panes with the shell the wheel is enough. Claude Code draws the conversation itself and you scroll
inside Claude: wheel, `PgUp`/`PgDn`; `Ctrl+O` opens the transcript, with `/` to search.

### Several screens (one view per terminal)

The first terminal attaches to `ufficio`; every extra terminal (a second monitor, a tablet while the PC
already has a terminal open) gets a **view**: `ufficio-2`, `ufficio-3`, ... (name at the bottom left).

- The views have the same windows and the same panes: Claude, Codex and the servers run only once.
- Each view picks its own window; a new view starts on a window no other terminal is looking at and, if
  there's none, creates one (which then stays).
- Zoom is per window, not per screen: to see different panes on different screens, put the panes in
  different windows (`Ctrl+b !`; to bring it back into the grid: `Ctrl+b :` and `join-pane -s :1`,
  where 1 is the window to take back).
- Closing the terminal makes the view go away; windows and programs stay. To see exactly the PC's
  screen: `Ctrl+b d` and then `tmux attach -t ufficio`.

## 4. Closing

- **Detach**: `Ctrl+b d`, or close the terminal window: nothing is lost.
- **Close a pane**: `exit` or `Ctrl+d` in the pane.
- **Close everything**: `tmux kill-session -t ufficio` (closes all the programs inside). At the next
  start the last saved layout comes back, unless you block the restore (below).

## 5. Save and restore

- **tmux-resurrect** saves to disk sessions, windows, panes with their sizes, each one's folder and the
  text that was on screen; **tmux-continuum** saves by itself every 15 minutes and restores the last save
  when tmux starts again.
- **Claude and Codex** reopen by themselves in their panes, with the conversation picker
  (`claude --resume`, `codex resume`). Servers started by hand (for example `pnpm dev`) have to be started
  again.
- **At shutdown** (if the setup had sudo) the system service `tmux-save-at-shutdown-<user>` saves the
  layout before any pane closes. If a pane is already closed it doesn't save: the last automatic save
  still holds.
- **Save now**: `Ctrl+b Ctrl+s`. **Restore by hand**: `Ctrl+b Ctrl+r`.
- **Start from scratch**: `touch ~/tmux_no_auto_restore` before rebooting; `rm ~/tmux_no_auto_restore`
  to turn the restore back on.
- The saves are in `~/.local/share/tmux/resurrect/` (`last` is the latest). The panes' text ends up in
  `pane_contents.tar.gz`: if a password or a token shows up in a terminal, it ends up there too.
- Service status and log: `systemctl --user status tmux-ufficio` · `journalctl --user -u tmux-ufficio`.
