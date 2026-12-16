# agents-pc-setup — notes for the agent

This repository sets up a PC for coding agents: Ubuntu (22.04, 24.04, 26.04 and derivatives) with
`./setup.sh`, macOS with `./mac/setup.sh`. Someone who opens you in this folder usually wants to know
**what to install on this PC**, or has a problem with the setup.

## Helping to choose what to install

1. Read `docs/STRUMENTI.en.md` (Italian: `docs/STRUMENTI.md`): profiles, what is installed by default,
   what can be added and when.
2. Ask what the PC is for, if it is not clear: does it **work and get reached** from other PCs
   (profile `remoto`), does it **open the other PCs** (`postazione`), or both (`entrambi`)? Which OS,
   how much RAM, an HDD or an SSD? How will the other PCs reach it (the home router's VPN such as
   WireGuard on a FRITZ!Box, Twingate, Tailscale)?
3. Look at what is there already: `./verify.sh` on Ubuntu (read only, no sudo); the saved answers in
   `~/.config/agents-pc-setup/scelte` (on PCs set up before the rename, `~/.config/agents-linux-setup` is a
   link to it).
4. Propose the profile and the extras with the exact commands (`./setup.sh --section NAME`,
   `./mac/setup.sh --profile …`, `gh repo clone andrea-barbato/<tool>` + its `install.sh`), saying why
   each one fits this PC. Do not suggest the memory protections for a `postazione`; do suggest them on a
   PC that runs test suites with little RAM.
5. Commands with sudo: follow the global sudo rule (a tmux window where the user types the password).

## Working on the repository

- Ubuntu: `setup.sh` runs `sections/NN-*.sh`; shared functions in `lib/common.sh` (bash 4). macOS:
  `mac/setup.sh`, standalone, for the bash 3.2 of macOS. Tools installed on the PCs: `tools/`.
- Every user message is bilingual: `t "english" "italiano"`. The answers are saved (`chiedi_sn`,
  `chiedi_tra`, `chiedi_lista`); `verify.sh` checks what each section leaves.
- Before a commit: `bash -n` and `shellcheck -x` on the scripts you changed (the CI runs them too).
