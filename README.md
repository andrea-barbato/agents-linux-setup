# agents-pc-setup

Italiano · [English](README.en.md)

Prepara un PC Ubuntu (22.04, 24.04, 26.04) o una derivata (Xubuntu, Linux Mint 21/22): aggiornamenti e
strumenti di base, desktop XFCE in stile Ubuntu, browser, tmux, protezioni contro la memoria esaurita,
accesso remoto con ssh, Twingate o Tailscale, agent da terminale (Claude Code, Codex, agy, Copilot CLI)
e i programmi di tutti i giorni. Ogni passo chiede prima se farlo, le risposte restano salvate e lo si
può rilanciare quando vuoi: quello che è già a posto non viene toccato.

È il livello **pubblico**: niente nomi di PC, utenti, indirizzi, token o configurazioni di lavoro. Quelli
stanno in un livello privato, a parte (vedi [sotto](#livello-privato)).

## Avvio rapido

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/andrea-barbato/agents-pc-setup.git
cd agents-pc-setup && ./setup.sh
```

Alla fine: riepilogo, cose da fare a mano (riavvio, nuovo accesso), accessi guidati (`./login.sh`) e,
se c'è, il livello privato. Controllo in qualsiasi momento: `./verify.sh`. Aggiornamenti: `./update.sh`.

Tutti i passi, nell'ordine giusto (BIOS, installazione, accessi, Twingate, verifica), sono nella
**[guida](docs/GUIDA.md)**.

## Mac

Su macOS c'è un setup a parte, `mac/setup.sh`, con tre profili: **remoto** (il Mac lavora e lo raggiungi
dagli altri PC: tmux, agent con le regole globali, ssh solo a chiave, niente stop con il caricatore,
strumenti personali), **postazione** (dal Mac apri gli altri PC: chiave ssh, WireGuard/Tailscale/Twingate,
kitty) ed **entrambi**.

```bash
xcode-select --install          # solo se git non c'è ancora
git clone https://github.com/andrea-barbato/agents-pc-setup.git
cd agents-pc-setup && ./mac/setup.sh --profile entrambi
```

Installa Homebrew se manca, chiede la lingua e salva le risposte in `~/.config/agents-pc-setup/scelte`.
Aggiornare, senza domande e solo quello che c'è: `./mac/update.sh` (Homebrew, Codex, Claude Code, agy, gli
strumenti `agents-*` clonati, tmux e regole globali; gli aggiornamenti di macOS li elenca soltanto).

## Cosa installare: chiedilo a un agent

Il consiglio è aprire un agent (Claude Code, Codex o agy) proprio in questa cartella e chiedergli cosa
installare sul tuo PC:

```bash
cd agents-pc-setup && claude      # oppure codex, o agy
```

> Cosa mi conviene installare su questo PC? Lo uso per …

L'agent legge [`AGENTS.md`](AGENTS.md) e la guida **[cosa installare](docs/STRUMENTI.md)**: profili,
quello che c'è già nell'installazione e gli strumenti da aggiungere secondo le esigenze (protezioni della
memoria, agents-test-queue, agents-mailbox, agents-chat-port, agents-app-bridge, desktop XFCE, programmi).
Su un PC nuovo, senza ancora un agent, prima il setup (il profilo `remoto` installa gli agent), poi la domanda.

## Lingua

All'inizio `setup.sh` chiede la lingua (English / Italiano) e se la ricorda: `login.sh`, `verify.sh`,
`update.sh` e gli strumenti installati usano la stessa. Per cambiarla: `--lang en` o `--lang it` (per
esempio `./setup.sh --lang it`).

## Profili

Al primo giro (o con `--profile`) il setup chiede il **profilo** del PC; le sezioni del profilo partono
con la risposta sì, le altre sono **extra** e partono con il no (una risposta già salvata vince).

| Profilo | Il PC… | Sezioni di base |
|---|---|---|
| `remoto` | lavora e lo raggiungi dagli altri PC | base, terminal (sessione all'avvio), protections, remote-access (ssh solo a chiave, una strada per entrare: VPN del router come WireGuard sul FRITZ!Box, connector Twingate o Tailscale; niente sospensione), agents (Claude Code, Codex, agy, regole globali, strumenti personali) |
| `postazione` | apre gli altri PC | base, terminal (solo la configurazione), remote-access (client Twingate/Tailscale, WireGuard di NetworkManager, chiave ssh, icone dei PC remoti), agents (proposto solo Claude Code, per chiedergli aiuto) |
| `entrambi` | tutte e due le cose | le due liste insieme |

Extra per tutti: desktop (XFCE, utile con poca RAM o se ti piace), browser, programs, remote-desktop.
Cosa conviene aggiungere e quando: **[cosa installare](docs/STRUMENTI.md)**.

## Ruoli

| Ruolo | PC | Cosa cambia |
|---|---|---|
| `pc` | portatile o fisso usato davanti, con sudo | desktop XFCE, browser, programmi grafici, Remmina, icone per i PC remoti |
| `server` | senza schermo, raggiunto con Twingate | solo strumenti da terminale; a richiesta un desktop remoto spento finché non serve |

Il ruolo si sceglie al primo giro (`pc` se il PC parte con la grafica) o con `--role pc|server`. Un
`server` può essere anche **senza sudo**: il setup fa la parte nella home e stampa, tutti insieme, i
comandi da mandare a chi amministra il PC.

## Sezioni

| Sezione | Ruoli | Cosa fa |
|---|---|---|
| `base` | pc, server | aggiornamenti (resta sulla stessa versione), git, curl, jq, build-essential, tmux, btop, ..., snap tolto se vuoi (Firefox passa al .deb di Mozilla con il suo profilo) e bloccato in apt, GitHub CLI dal repository di GitHub, kernel HWE a richiesta |
| `desktop` | pc | XFCE accanto al desktop che c'è (su Xubuntu e Mint XFCE solo quello che manca), pannello e tema in stile Ubuntu con copia di quello di prima, `~/.xsessionrc` per le sessioni X11 dopo GNOME |
| `browser` | pc | Google Chrome (repository di Google); Firefox `.deb` dal repository di Mozilla, o snap se lo hai tenuto; Microsoft Edge a richiesta (predefinito: no) |
| `terminal` | pc, server | tmux: mouse, copia negli appunti, nome della chat sopra ogni pannello, salvataggio e ripristino, sessione all'accensione ([guida](docs/tmux.md)) |
| `protections` | pc, server | zram (grande quanto la RAM, al massimo 8 GB) + earlyoom + sysctl, swap su HDD tolta; tetto di memoria per sessione di Claude Code e hook che ferma i test pesanti; cartelle private a richiesta; driver NVIDIA se serve |
| `remote-access` | pc, server | ssh solo a chiave, client Twingate, protezioni (mai uccisi per memoria, riavvio dopo un crash del kernel), niente sospensione con l'alimentatore a richiesta, connector Twingate in Docker a richiesta, Tailscale a richiesta; sul pc le icone per i PC remoti ([guida](docs/remote-pcs.md)) |
| `agents` | pc, server | Claude Code, Codex, agy, Copilot CLI; chat di Claude Code mai cancellate, status line; a richiesta gli strumenti per agenti di GitHub (risposta predefinita: no). Alla fine del setup (e a ogni `update.sh`) `tools/agent-rules.sh` scrive tre regole brevi per tutti gli agent in `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`: script, comandi e file degli agent in inglese; sudo solo in una finestra tmux dove la password la scrivi tu; ogni PR aperta da un agent finisce con la provenienza (toolchain, modello ed effort, PC, data, chat e comando per riprenderla; nei repo pubblici solo toolchain, modello, data, id della chat e comando per riprenderla, senza percorso) |
| `programs` | pc, server | Node con nvm sempre; a gruppi, ognuno con una lista da spuntare: sviluppo (Docker, Python, VS Code), PostgreSQL (psql, pgAdmin), Azure e Kubernetes (Azure CLI, Functions Core Tools, kubectl), ufficio e media (suite, VLC, CopyQ, Timeshift), Discord, Bruno o Postman. Su un PC leggero (8 GB o meno, o HDD) VS Code e le app Flathub partono non spuntati |
| `remote-desktop` | server | XFCE minimo + Chrome su VNC (solo 127.0.0.1, con tunnel ssh), comando `remote-desktop on/off/status`, skill per gli agent |

Da dove arrivano i programmi: dai repository ufficiali di chi li fa, con la chiave in
`/etc/apt/keyrings` (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin,
Twingate, Tailscale); da Ubuntu (LibreOffice, VLC, CopyQ, Timeshift, Remmina, TigerVNC, whiptail, xclip);
da Flathub (Discord, Bruno, Postman, OnlyOffice); dagli installer ufficiali nella home (Claude Code, agy);
kitty ufficiale, in una versione fissa controllata con sha256, in `~/.local/kitty.app`; da npm
con Node di nvm (Codex, Copilot CLI, Azure Functions Core Tools).

### Accesso remoto: Tailscale e PC remoti

- **All'avvio** parte solo quello che rende raggiungibile questo PC: ssh, il connector Twingate (con
  Docker) e Tailscale se scegli di tenerlo raggiungibile. Il collegamento verso gli altri PC (client
  Twingate, Tailscale altrimenti) si accende quando apri un PC remoto, e l'accesso, se serve, arriva lì.
- **Tailscale** (a richiesta, risposta predefinita no): un'alternativa a Twingate, comoda tra i tuoi PC.
  Lo installi su tutti e due, fai l'accesso con `./login.sh tailscale` e si trovano per nome: niente
  porte aperte sul router, funziona anche senza IP pubblico.
- **PC remoti** (`remote-pcs`, sul pc, risposta predefinita sì): icone che aprono un terminale già
  collegato a un altro PC, dentro il suo tmux, con le porte inoltrate scelte da un menu. Ci arrivano
  con Twingate, Tailscale, WireGuard o un'altra VPN di NetworkManager, o in rete diretta. Tutto nella
  **[guida dei PC remoti](docs/remote-pcs.md)**.

## Opzioni

```bash
./setup.sh                      # tutte le sezioni del ruolo
./setup.sh --section NOME       # solo quella sezione (si può ripetere)
./setup.sh --ask                # richiede anche le scelte già salvate (e la lingua)
./setup.sh --defaults           # nessuna domanda: scelte salvate o le predefinite
./setup.sh --profile remoto     # profilo senza domanda: remoto, postazione o entrambi
./setup.sh --role server        # ruolo senza domanda
./setup.sh --no-sudo            # solo la parte nella home
./setup.sh --lang en            # lingua dei messaggi, en o it (resta salvata)
./setup.sh --list               # sezioni e scelte salvate
```

Le scelte sono in `~/.config/agents-pc-setup/scelte` (una riga `chiave=valore`): si possono anche cancellare
a mano. Ogni sezione si lancia anche da sola: `./sections/04-terminal.sh`.

Rilanciando, le risposte nuove prendono il posto di quelle di prima (anche il profilo: `--profile`). Il setup
**non disinstalla mai niente**: per togliere qualcosa ci sono i comandi in
[cosa installare → Togliere qualcosa](docs/STRUMENTI.md#togliere-qualcosa).

## Livello privato

Quello che è solo tuo (nomi dei PC, `~/.ssh/config`, server di pgAdmin, lanciatori di PWA, progetti di
lavoro) va in un repository privato a parte. Due agganci:

- **`~/.config/agents-pc-setup/after.sh`**: se c'è, `setup.sh` lo lancia alla fine del giro completo, solo se
  è tuo e nessun altro può modificarlo. Riceve `LINUX_SETUP_DIR`, `LINUX_SETUP_ROLE` (`pc`/`server`),
  `LINUX_SETUP_SUDO` (`1`/`0`) e `LINUX_SETUP_BASE` (per esempio `noble`). Di solito è una riga che
  lancia lo script del repository privato.
- **`~/.config/agents-pc-setup/launchers.txt`**: icone in più nel pannello XFCE, stesso formato di
  `desktop/xfce/launchers.txt` (nomi di file `.desktop` o percorsi completi).

Gli strumenti per agenti della sezione `agents` (bridge Telegram/Discord, cambio account di Claude, ripresa
automatica di Codex, chatport, ricerca nelle chat) arrivano dai repository dell'account GitHub `andrea-barbato`,
solo se si risponde di sì (la risposta predefinita è no). Un altro account: `GITHUB_OWNER=account
./setup.sh`; un altro elenco: `PERSONAL_TOOLS="repo1 repo2"`.

## Documentazione

- **[docs/STRUMENTI.md](docs/STRUMENTI.md)**: cosa installare, secondo le esigenze.
- **[docs/GUIDA.md](docs/GUIDA.md)**: come funziona, procedura per un PC nuovo, server senza sudo, uso
  quotidiano, risoluzione problemi, file di sistema scritti.
- **[docs/tmux.md](docs/tmux.md)**: guida rapida di tmux.
- **[docs/remote-pcs.md](docs/remote-pcs.md)**: icone per i PC remoti, porte inoltrate, Tailscale e VPN.

## Licenza

[MIT](LICENSE).
