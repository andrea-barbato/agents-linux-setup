---
name: remote-desktop
description: Turns on and off the remote desktop (XFCE over VNC, 127.0.0.1 only) of a server without a screen. Use it when a task needs a browser "with the window" on this PC, for example an end-to-end test that does not run headless or logging in to the Claude in Chrome extension; it is not needed for headless tests or for xvfb-run.
---

# Remote desktop (server without a screen)

This PC has a light desktop (XFCE, Google Chrome) that stays **off** until it is needed.
It is managed by the `remote-desktop` command (in `~/.local/bin`, no sudo):

```bash
remote-desktop status         # on or off, and how to connect
remote-desktop on             # turns it on (turns itself off after 8 hours; --hours N to change it)
remote-desktop off            # turns it off
```

The screen is `:5` (port 5905, on 127.0.0.1 only). With the desktop on, a graphical program started
from a terminal goes there with `DISPLAY=:5`, for example `DISPLAY=:5 google-chrome &`.

## When to turn it on

- A browser test that must run with the window (headed): extensions, login windows, a problem that
  only shows with the real browser.
- Logging in to the Claude in Chrome extension or to a site that asks for an interactive login: the
  person connects with a VNC client and completes the login themselves. You do not type the passwords.

## When it is NOT needed

- Most end-to-end tests run headless (Playwright and Puppeteer do it by default): no desktop.
- A program that wants a screen but nobody needs to watch it: `xvfb-run -a command` (a virtual screen
  that goes away when the command ends).

## Rules

1. First `remote-desktop status`. If it is already on, someone is using it: use it, but do not turn
   it off yourself.
2. If you turned it on, **turn it off as soon as you are done** with `remote-desktop off`, even if the
   task fails. Leave it on only if the person still has to connect, and tell them.
3. If the password is missing (`remote-desktop status` says so), do not choose it yourself: ask the
   person to run `remote-desktop password` in a terminal.
4. If the person has to watch or click, pass on the connection instructions printed by
   `remote-desktop on` (ssh tunnel through Twingate, then a VNC client such as Remmina).
