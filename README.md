# agents-linux-setup

Italiano · [English](README.en.md)

Prepara un PC Ubuntu (22.04, 24.04, 26.04) o una derivata (Xubuntu, Linux Mint 21/22): aggiornamenti e
strumenti di base, desktop XFCE in stile Ubuntu, browser, tmux, protezioni contro la memoria esaurita,
accesso remoto con ssh e Twingate, agent da terminale (Claude Code, Codex, agy, Copilot CLI) e i
programmi di tutti i giorni. Ogni passo chiede prima se farlo, le risposte restano salvate e lo si può
rilanciare quando vuoi: quello che è già a posto non viene toccato.

È il livello **pubblico**: niente nomi di PC, utenti, indirizzi, token o configurazioni di lavoro. Quelli
stanno in un livello privato, a parte (vedi [sotto](#livello-privato)).

## Avvio rapido

```bash
sudo apt update && sudo apt install -y git gh
gh auth login --web
gh repo clone andrea-barbato/agents-linux-setup ~/coding/andrea-barbato/agents-linux-setup
cd ~/coding/andrea-barbato/agents-linux-setup && ./setup.sh
```

Alla fine: riepilogo, cose da fare a mano (riavvio, nuovo accesso), accessi guidati (`./login.sh`) e,
se c'è, il livello privato. Controllo in qualsiasi momento: `./verifica.sh`. Aggiornamenti: `./aggiorna.sh`.

Tutti i passi, nell'ordine giusto (BIOS, installazione, accessi, Twingate, verifica), sono nella
**[guida](docs/GUIDA.md)**.

## Ruoli

| Ruolo | PC | Cosa cambia |
|---|---|---|
| `pc` | portatile o fisso usato davanti, con sudo | desktop XFCE, browser, programmi grafici, Remmina |
| `server` | senza schermo, raggiunto con Twingate | solo strumenti da terminale; a richiesta un desktop remoto spento finché non serve |

Il ruolo si sceglie al primo giro (`pc` se il PC parte con la grafica) o con `--ruolo pc|server`. Un
`server` può essere anche **senza sudo**: il setup fa la parte nella home e stampa, tutti insieme, i
comandi da mandare a chi amministra il PC.

## Sezioni

| Sezione | Ruoli | Cosa fa |
|---|---|---|
| `base` | pc, server | aggiornamenti (resta sulla stessa versione), git, curl, jq, build-essential, tmux, btop, ..., GitHub CLI dal repository di GitHub, kernel HWE a richiesta |
| `desktop` | pc | XFCE accanto al desktop che c'è (su Xubuntu e Mint XFCE solo quello che manca), pannello e tema in stile Ubuntu con copia di quello di prima, `~/.xsessionrc` per le sessioni X11 dopo GNOME |
| `browser` | pc | Google Chrome (repository di Google); Firefox `.deb` dal repository di Mozilla o snap, a scelta |
| `terminale` | pc, server | tmux: mouse, copia negli appunti, nome della chat sopra ogni pannello, salvataggio e ripristino, sessione all'accensione ([guida](docs/tmux.md)) |
| `protezioni` | pc, server | zram + earlyoom + sysctl; tetto di memoria per sessione di Claude Code e hook che ferma i test pesanti; cartelle private a richiesta; driver NVIDIA se serve |
| `accesso-remoto` | pc, server | ssh solo a chiave, client Twingate, protezioni (mai uccisi per memoria, riavvio dopo un crash del kernel), niente sospensione con l'alimentatore a richiesta, connector Twingate in Docker a richiesta |
| `agenti` | pc, server | Claude Code, Codex, agy, Copilot CLI; chat di Claude Code mai cancellate, status line; a richiesta gli strumenti per agenti di GitHub (risposta predefinita: no) |
| `programmi` | pc, server | sviluppo (Docker, Node con nvm, Python, psql, VS Code), Azure e Kubernetes, ufficio e media, Discord, Bruno o Postman |
| `desktop-remoto` | server | XFCE minimo + Chrome su VNC (solo 127.0.0.1, con tunnel ssh), comando `desktop-remoto on/off/stato`, skill per gli agent |

Da dove arrivano i programmi: dai repository ufficiali di chi li fa, con la chiave in
`/etc/apt/keyrings` (GitHub CLI, Chrome, Mozilla, Docker, Microsoft, Kubernetes, PostgreSQL, pgAdmin,
Twingate); da Ubuntu (LibreOffice, VLC, CopyQ, Timeshift, Remmina, TigerVNC); da Flathub (Discord, Bruno,
Postman, OnlyOffice); dagli installer ufficiali nella home (Claude Code, agy); da npm con Node di nvm
(Codex, Copilot CLI, Azure Functions Core Tools).

## Opzioni

```bash
./setup.sh                    # tutte le sezioni del ruolo
./setup.sh --sezione NOME     # solo quella sezione (si puo' ripetere)
./setup.sh --chiedi           # richiede anche le scelte gia' salvate
./setup.sh --predefinite      # nessuna domanda: scelte salvate o le predefinite
./setup.sh --ruolo server     # ruolo senza domanda
./setup.sh --senza-sudo       # solo la parte nella home
./setup.sh --elenco           # sezioni e scelte salvate
```

Le scelte sono in `~/.config/agents-linux-setup/scelte` (una riga `chiave=valore`): si possono anche cancellare
a mano. Ogni sezione si lancia anche da sola: `./sezioni/04-terminale.sh`.

## Livello privato

Quello che è solo tuo (nomi dei PC, `~/.ssh/config`, server di pgAdmin, lanciatori di PWA, progetti di
lavoro) va in un repository privato a parte. Due agganci:

- **`~/.config/agents-linux-setup/dopo.sh`**: se c'è, `setup.sh` lo lancia alla fine del giro completo, solo se
  è tuo e nessun altro può modificarlo. Riceve `LINUX_SETUP_DIR`, `LINUX_SETUP_RUOLO` (`pc`/`server`),
  `LINUX_SETUP_SUDO` (`1`/`0`) e `LINUX_SETUP_BASE` (per esempio `noble`). Di solito è una riga che
  lancia lo script del repository privato.
- **`~/.config/agents-linux-setup/lanciatori.txt`**: icone in più nel pannello XFCE, stesso formato di
  `desktop/xfce/lanciatori.txt` (nomi di file `.desktop` o percorsi completi).

Gli strumenti per agenti della sezione `agenti` (bridge Telegram/Discord, cambio account di Claude, ripresa
automatica di Codex, chatport, ricerca nelle chat) arrivano dai repository dell'account GitHub `andrea-barbato`,
solo se si risponde di sì (la risposta predefinita è no). Un altro account: `GITHUB_PROPRIETARIO=account
./setup.sh`; un altro elenco: `STRUMENTI_PERSONALI_LISTA="repo1 repo2"`.

## Documentazione

- **[docs/GUIDA.md](docs/GUIDA.md)**: come funziona, procedura per un PC nuovo, server senza sudo, uso
  quotidiano, risoluzione problemi, file di sistema scritti.
- **[docs/tmux.md](docs/tmux.md)**: guida rapida di tmux.

## Licenza

[MIT](LICENSE).
