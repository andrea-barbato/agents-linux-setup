# Guida: preparare un PC Ubuntu da usare anche da remoto

Italiano · [English](GUIDA.en.md)

## Indice

1. [Come funziona](#1-come-funziona)
2. [Cosa c'è nel repository](#2-cosa-cè-nel-repository)
3. [Preparare un PC nuovo](#3-preparare-un-pc-nuovo)
4. [Server senza sudo](#4-server-senza-sudo)
5. [Uso quotidiano](#5-uso-quotidiano)
6. [Risoluzione problemi](#6-risoluzione-problemi)
7. [Riferimenti rapidi](#7-riferimenti-rapidi)

## 1. Come funziona

**Due livelli.** Questo repository è il livello **pubblico**: tutto quello che vale per qualsiasi PC
(programmi, protezioni, tmux, accesso remoto, agent da terminale). Il livello **privato** (un tuo
repository a parte) aggiunge il resto: nomi dei PC, configurazioni ssh e database di lavoro, lanciatori
del pannello che puntano a cose tue. Si aggancia con `~/.config/agents-linux-setup/after.sh`, che `setup.sh`
lancia alla fine (vedi il [README](../README.md#livello-privato)).

**Due ruoli.**

- `pc`: portatile o fisso usato davanti, con sudo e il desktop XFCE.
- `server`: senza schermo, raggiunto da remoto con Twingate. Funziona anche **senza sudo**: fa la parte
  nella home e stampa i comandi da mandare a chi amministra il PC.

**Domande una volta sola.** Ogni sezione chiede prima se farla, e ogni scelta resta in
`~/.config/agents-linux-setup/scelte` (righe `chiave=valore`). Rilanciando `./setup.sh` non chiede di nuovo e
non tocca quello che è già a posto; `--ask` richiede tutto.

**Due lingue.** All'inizio `setup.sh` chiede la lingua (English / Italiano) e se la ricorda: `login.sh`,
`verify.sh`, `update.sh` e gli strumenti installati usano la stessa. `--lang en` o `--lang it` la cambia.

**Accesso remoto**, quando un PC deve essere raggiungibile da fuori:

```
 Tuo dispositivo (client Twingate + terminale ssh)
        │  1. ssh a "mio-pc.internal" (alias della risorsa Twingate)
        ▼
 Cloud Twingate ── controlla utente e accesso ──┐
        │                                        │
        ▼  2. il traffico arriva al connector    │
 Connector Twingate (container Docker "twingate-*", su questo PC o su un altro della stessa rete)
        │  3. il connector apre la porta 22 su 172.17.0.1 (= il PC, visto da dentro Docker)
        ▼
 PC: sshd (solo chiavi) ──► bash ──► tmux, sessione "ufficio" (Claude Code, Codex, ...)
        └─ a richiesta: desktop remoto su VNC, solo su 127.0.0.1, attraverso un tunnel ssh
```

- Il connector si collega lui verso internet: funziona su qualsiasi rete, senza aprire porte sul router.
- Con il connector sullo stesso PC, la risorsa Twingate punta a `172.17.0.1` con un **alias**: l'indirizzo
  non cambia mai (Docker è fissato su `172.17.0.1`), è l'alias che distingue i PC.
- Tutto parte da solo all'accensione, anche senza fare l'accesso: Docker e connector, ssh, la sessione
  tmux con la griglia salvata.
- Le protezioni evitano di perdere l'accesso: connector, Docker, rete e ssh non vengono mai chiusi per
  memoria esaurita; il connector viene riavviato se si blocca; con l'alimentatore il PC non si sospende
  (se lo scegli); dopo un crash del kernel si riavvia da solo.

**Tailscale**, in alternativa a Twingate (a richiesta, risposta predefinita no): comodo tra i tuoi PC.
Lo installi su tutti e due, fai l'accesso e si trovano per nome; niente porte aperte sul router,
funziona anche senza IP pubblico. Vedi il [passo F](#f-in-alternativa-tailscale).

**PC remoti** (sul `pc`): icone che aprono un terminale già collegato a un altro PC, dentro il suo tmux,
con le porte inoltrate scelte da un menu. Guida: [remote-pcs.md](remote-pcs.md).

## 2. Cosa c'è nel repository

| Percorso | Cosa fa |
|---|---|
| `setup.sh` | Il setup: chiede la lingua, rileva distribuzione e ruolo, poi le sezioni, il riepilogo, gli accessi guidati e `after.sh`. |
| `sections/01-base.sh` | Aggiornamenti, strumenti di base, snap tolto se vuoi e bloccato in apt (prima Firefox passa al .deb di Mozilla), GitHub CLI dal repository di GitHub, kernel HWE a richiesta. |
| `sections/02-desktop.sh` | (pc) XFCE con pannello e tema in stile Ubuntu, `~/.xsessionrc` per le sessioni X11 dopo GNOME. |
| `sections/03-browser.sh` | (pc) Google Chrome; Firefox dal repository di Mozilla, o snap se lo hai tenuto. |
| `sections/04-terminal.sh` | tmux (vedi [tmux.md](tmux.md)). |
| `sections/05-protections.sh` | Memoria esaurita (zram, earlyoom, sysctl), difese per gli agent, cartelle private, driver NVIDIA. |
| `sections/06-remote-access.sh` | ssh solo a chiave, client Twingate, protezioni, niente sospensione, connector, Tailscale, Remmina e PC remoti (pc). |
| `sections/07-agents.sh` | Claude Code, Codex, agy, Copilot CLI, impostazioni di Claude Code, strumenti personali. |
| `sections/08-programs.sh` | Sviluppo, PostgreSQL, Azure e Kubernetes, ufficio e media, Discord, client per le API: una domanda per gruppo e una lista da spuntare (`programmi.<gruppo>.<voce>` nelle scelte). |
| `sections/09-remote-desktop.sh` | (server) desktop leggero su VNC, spento finché non serve, e la skill per gli agent. |
| `login.sh` | Accessi guidati (GitHub, git, ssh, agent, Twingate, Tailscale, bridge, ...); `--list` solo lo stato. |
| `verify.sh` | Controllo in sola lettura, sezione per sezione (✅ ⚠️ ❌); `./verify.sh remote-access` solo quella. |
| `update.sh` | Aggiorna sistema, agent, strumenti e configurazione. |
| `lib/common.sh` | Funzioni comuni (lingua, domande, apt, repository, Flathub, nvm). |
| `tools/` | Script che le sezioni usano e che si possono lanciare da soli (quasi tutti hanno `--check`). |
| `desktop/xfce/` | Pannello XFCE: `install.sh`, `launchers.txt`, il blocco di `~/.xsessionrc`. |
| `skills/remote-desktop/` | Skill per Claude Code e Codex: quando accendere il desktop remoto e di spegnerlo dopo. |

Ogni sezione si può lanciare anche da sola: `./sections/05-protections.sh` (stesse opzioni di `setup.sh`),
oppure `./setup.sh --section protections`.

## 3. Preparare un PC nuovo

I comandi vanno lanciati in un **terminale vero** sul PC (o in ssh): sudo deve poter chiedere la password.

### A. Prima di installare

- **BIOS/UEFI**, per un PC da raggiungere da remoto: "Restore on AC Power Loss" → "Power On" (dopo un
  blackout si riaccende da solo).
- **Rete**: per un fisso usato da remoto, meglio il cavo.
- **Cifratura del disco**: su un PC da raggiungere da remoto, **no**. A ogni accensione (anche dopo un
  riavvio automatico) si fermerebbe a chiedere la password, e da remoto non c'è nessuno a scriverla.

### B. Installazione

Ubuntu 22.04, 24.04 o 26.04, oppure una derivata: Xubuntu, Linux Mint 21/22. Spunta "software di terze
parti per grafica e Wi-Fi". Debian e LMDE non sono supportate (lo script si ferma e lo dice).

### C. Primo avvio

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/andrea-barbato/agents-linux-setup.git ~/coding/andrea-barbato/agents-linux-setup
cd ~/coding/andrea-barbato/agents-linux-setup && ./setup.sh
```

`setup.sh` chiede la lingua (English / Italiano), poi mostra "Prima di iniziare": le distribuzioni
supportate e, per un PC da raggiungere da remoto, cifratura del disco e cavo di rete (li controlla da
solo) più il promemoria del BIOS. La prima volta aspetta Invio, così puoi fermarti. Poi il ruolo (`pc`
se il PC parte con la grafica) e una sezione alla volta. Le sezioni lunghe (apt, Docker, Node) lavorano da sole: la password di sudo resta
valida finché lo script lavora.

### D. Accessi

Alla fine `setup.sh` propone gli accessi guidati (`./login.sh`, rilanciabile quando vuoi). Per ognuno
controlla se è già fatto; se no spiega a cosa serve e lancia il comando ufficiale. Token e password li
scrivi tu nelle finestre o nelle domande dei programmi, mai sulla riga di comando. Uno solo:
`./login.sh twingate`, `./login.sh tailscale`, ...

Dopo gli accessi, se gli strumenti personali erano rimasti indietro (servono gh con l'accesso), il setup
li installa subito; altrimenti: `./setup.sh --section agents`.

### E. Accesso remoto con Twingate

1. **Chiedi all'admin di Twingate** una risorsa per il PC: indirizzo `172.17.0.1` (se il connector è sullo
   stesso PC) e un alias, per esempio `mio-pc.internal`; porta TCP 22; accesso solo al tuo utente. Se il
   connector deve stare su questo PC, anche un connector nuovo (tipo Docker) nella Remote Network giusta.
2. **Connector**: nella sezione `remote-access` rispondi sì al connector. Poi `./login.sh twingate`
   (o `twingate-connector create`): chiede rete e token, nascosti mentre li incolli, e li passa a Docker con
   un file temporaneo leggibile solo da te. I token restano solo dentro il container.
3. **Chiave ssh**: dal dispositivo da cui ti colleghi, `ssh-copy-id utente@mio-pc.internal` (da un pc con
   `remote-pcs` lo propone la sua icona quando aggiungi il PC); poi
   `./setup.sh --section remote-access` toglie l'accesso con la password.
4. **Impronte della chiave del PC**, da confrontare al primo collegamento:
   `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`.

### F. In alternativa: Tailscale

1. Nella sezione `remote-access` rispondi sì a Tailscale, **su tutti e due i PC**: lo installa dal
   repository ufficiale di Tailscale, con la chiave controllata dall'impronta.
2. `./login.sh tailscale`: lancia `sudo tailscale up --operator=$USER` e l'accesso si fa nel browser.
3. I PC si trovano per nome: `ssh utente@nome-del-pc`. Niente porte aperte sul router, niente IP pubblico.
4. Per un PC che resta a casa, nella console di amministrazione di Tailscale disattiva la scadenza della
   chiave (key expiry): se no, dopo qualche mese esce dalla rete finché non rifai l'accesso.

Chiave ssh e impronte come ai punti 3 e 4 del passo E.

### G. Verifica

```bash
./verify.sh            # tutto ✅; i ⚠️ dicono cosa manca e come rimediare
```

## 4. Server senza sudo

Con un utente che non è amministratore (o con `--no-sudo`) il setup fa solo la parte nella home:
tmux, Node con nvm, agent, gh e kubectl in `~/.local/bin`, difese di memoria per Claude Code, desktop
remoto (se Xvnc c'è già). Alla fine stampa, tutti insieme, i **comandi per l'admin** (`sudo apt install
...`, repository con la loro chiave, `loginctl enable-linger`, ...). Quando l'admin li ha eseguiti,
rilancia `./setup.sh`: le scelte sono già salvate e fa solo quello che mancava.

## 5. Uso quotidiano

- **Aggiornare tutto**: `./update.sh` (sistema, agent, strumenti personali, plugin di tmux e
  configurazione). Non ricrea il connector Twingate: se c'è un'immagine nuova dice di lanciare
  `twingate-connector update` (l'accesso remoto cade per una decina di secondi; il lavoro arriva in fondo
  anche se lo lanci via ssh attraverso lo stesso connector).
- **tmux**: [tmux.md](tmux.md).
- **PC remoti** (pc): l'icona "PC remoti" nel menu delle applicazioni aggiunge un PC; poi un clic
  sull'icona del PC apre il terminale già collegato. Porte inoltrate: `Ctrl+Alt+P` nella finestra.
  Tutto in [remote-pcs.md](remote-pcs.md).
- **Desktop remoto** (server): `remote-desktop on` (o `remote-desktop on --hours 4`), collegati come dice
  lui (tunnel ssh + Remmina), `remote-desktop off` quando hai finito. Si spegne comunque da solo dopo 8 ore
  (o dopo quelle di `--hours`).
- **Stato degli accessi**: `./login.sh --list`.
- **Lingua**: `./setup.sh --lang en` o `--lang it` (vale anche per gli altri script e gli strumenti).

## 6. Risoluzione problemi

### In Twingate il PC non si vede
1. Il PC è acceso e in rete?
2. Connector bloccato: `twingate-connector status`. Se l'ultimo stato non è `Online` o c'è
   `access denied`: `docker restart twingate-<nome>`. Il controllo automatico lo fa da solo entro 5-10
   minuti (`journalctl --user -u twingate-connector-watchdog`).
3. Container fermo: `docker ps -a | grep twingate` → `docker start <nome>`.
4. Il connector usa i DNS del PC e si blocca quando quelli cadono: `twingate-connector fix-dns` gli dà DNS
   propri (1.1.1.1, 9.9.9.9).

### Dopo un cambio di rete non mi collego più
La risorsa deve puntare a `172.17.0.1` con un alias, non all'IP della Wi-Fi. Controlla
`ip -4 addr show docker0`: deve esserci `172.17.0.1/16` (lo fissa `tools/remote-protections.sh
--docker-bip`, dal riavvio successivo di Docker).

### In Tailscale il PC non si vede
`tailscale status` su tutti e due i PC: devono esserci e risultare online. Se un PC è uscito dalla rete
dopo qualche mese, la sua chiave è scaduta: `./login.sh tailscale` su quel PC, poi disattiva la scadenza
nella console di Tailscale.

### L'icona di un PC remoto non si collega
La finestra dice come ci si arriva e cosa controllare (`twingate status`, `tailscale status`,
`nmcli connection show --active`). Per i dettagli: `ssh -v <pc>`. Vedi [remote-pcs.md](remote-pcs.md).

### Il PC si è sospeso e non risponde
- Coperchio chiuso: `tools/remote-protections.sh --check` deve dire che il PC non si sospende.
- Sospensione per inattività: `./setup.sh --section remote-access` e sì a "Mai sospendere con
  l'alimentatore".
- Dopo un blackout: impostazione del BIOS "Restore on AC Power Loss".
- Crash del kernel: si riavvia da solo dopo 20 secondi; il log è in `/var/lib/systemd/pstore`.

### Il PC rallenta, le app si chiudono da sole
Memoria esaurita: earlyoom chiude un processo prima che il PC si blocchi (notifica sul desktop).
Stato: `tools/system-memory.sh --check`. Cause tipiche: suite di test intere in parallelo, più
server di sviluppo accesi. Claude Code ha un tetto per sessione: `tools/agent-memory.sh --check`.

### `gh` dice "token invalid" o il browser ha perso le password
Il portachiavi del desktop è bloccato (succede con l'accesso automatico). Da qualsiasi terminale, anche
ssh: `unlock-keyring`.

### Da un pannello tmux il browser non si apre (`gh auth login`, `az login`)
Il pannello è nato all'accensione, prima dell'accesso grafico. I pannelli riprendono schermo e agent ssh
da soli prima di ogni comando; in un pannello aperto prima dell'aggiornamento: `source ~/.bashrc`. In
alternativa: `az login --use-device-code`, `gh auth login --web` (codice da confermare altrove).

### La griglia tmux non è tornata dopo il riavvio
`systemctl --user status tmux-ufficio` deve essere `active (running)`; `Ctrl+b Ctrl+r` ripristina a mano;
il ripristino non parte se esiste `~/tmux_no_auto_restore`.

### Docker non parte dopo una modifica a `/etc/docker/daemon.json`
`sudo dockerd --validate --config-file /etc/docker/daemon.json`; se non è valido correggilo o cancellalo,
poi `sudo systemctl start docker`. Senza Docker non c'è il connector, quindi niente accesso remoto.

### Un repository apt dà errore "Conflicting values set for option Signed-By"
Lo stesso repository è in due file con chiavi diverse (per esempio uno scritto a mano e uno da un
programma). Tienine uno: `grep -r <indirizzo> /etc/apt/sources.list.d/` e cancella il doppione. Il setup
non aggiunge un repository che trova già configurato.

## 7. Riferimenti rapidi

### Comandi di stato

```bash
./verify.sh                              # tutto
./verify.sh remote-access                # solo quella sezione (logins: solo gli accessi)
./login.sh --list                        # accessi
tools/system-memory.sh --check           # zram, earlyoom, processi chiusi
tools/agent-memory.sh --check            # tetto di Claude Code e hook
tools/remote-protections.sh --check      # accesso remoto (senza sudo)
twingate-connector status                # connector
tailscale status                         # Tailscale: i PC della rete
remote-pcs list                          # PC remoti e porte inoltrate
remote-desktop status                    # desktop remoto
```

### File di sistema scritti dal setup

| File | Da |
|---|---|
| `/etc/apt/keyrings/*.gpg`, `/etc/apt/sources.list.d/*.list` | repository aggiunti (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin, Twingate, Tailscale) |
| `/etc/apt/preferences.d/mozilla` | Firefox dal repository di Mozilla |
| `/etc/systemd/zram-generator.conf`, `/etc/default/earlyoom`, `/etc/sysctl.d/90-memory-pressure.conf`, `/usr/local/bin/earlyoom-notify` | memoria esaurita |
| `/etc/ssh/sshd_config.d/05-agents-linux-setup.conf` | ssh solo a chiave |
| `/etc/systemd/system/*.service.d/90-remote-access-oom.conf`, `protect-twingate-oom.service` | accesso remoto mai ucciso per memoria |
| `/etc/sysctl.d/90-panic-reboot.conf` | riavvio dopo un crash del kernel |
| `/etc/systemd/logind.conf.d/90-lid-ac.conf`, `/etc/dconf/db/gdm.d/90-agents-linux-setup-power` | niente sospensione con l'alimentatore |
| `/etc/docker/daemon.json` | Docker fisso su 172.17.0.1 (solo se non c'era) |
| `/etc/systemd/system/tmux-save-at-shutdown-<utente>.service` | salvataggio della griglia tmux allo spegnimento |
| `/etc/sysctl.d/60-agy-userns.conf` | sandbox di agy (solo se scelto) |
