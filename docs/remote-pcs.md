# PC remoti: un terminale su un altro PC, con un clic

Italiano · [English](remote-pcs.en.md)

`remote-pcs` crea icone che aprono un terminale già collegato con ssh a un altro PC, dentro il suo tmux,
con le porte inoltrate scelte da un menu. Lo installa la sezione `remote-access` sul ruolo `pc` (risposta
predefinita sì), in `~/.local/bin`, insieme a kitty ufficiale (versione fissa, controllata con sha256,
in `~/.local/kitty.app`; sui PC non x86_64 il kitty di Ubuntu), whiptail (i menu) e xclip (gli appunti).
`./update.sh` lo aggiorna e riscrive icone e configurazione di ssh.

Sul PC da raggiungere serve il server ssh (sezione `remote-access`). Se ha anche la sessione tmux
automatica (sezione `terminal`, vedi [tmux.md](tmux.md)), la finestra si apre direttamente nel suo tmux.

> Questa guida descrive la versione Ubuntu. Su **macOS** lo strumento è lo stesso (stessi comandi, stessa
> configurazione di ssh e stesse porte), ma le icone sono applicazioni `.app` e qualche dettaglio cambia:
> vedi [§7 macOS](#7-macos).

## 1. Le icone

- **"PC remoti"**, nel menu delle applicazioni: aggiungi o togli un PC, porte inoltrate, elenco dei PC.
  Con il tasto destro: "Aggiungi un PC".
- **Un'icona per PC**, con il nome che scegli (per esempio "Casa"): apre una finestra di kitty collegata
  al PC. Nella finestra:
  - quello che copi col mouse nel tmux del PC arriva negli appunti di qui;
  - `Ctrl+V` con un'immagine negli appunti (uno screenshot, "Copia immagine" dal browser, file immagine
    copiati da una cartella) la copia sul PC, in `~/.cache/remote-pcs-images/`, e ne incolla il percorso:
    Claude Code allega l'immagine. Senza immagine il PC riceve `Ctrl+V` come sempre;
  - il testo incollato arriva pulito: fine riga di Windows come quelli di Linux, niente spazi in fondo
    alle righe;
  - `Ctrl+Alt+P` apre il menu delle porte inoltrate;
  - chiudere la finestra stacca solo ssh, senza domande: le sessioni restano nel tmux del PC.

  Le finestre hanno i colori di GNOME Terminal su Ubuntu; il `kitty.conf` normale, se c'è, non cambia.
  Senza kitty le icone usano il terminale del desktop: niente `Ctrl+Alt+P`, niente immagini, e la copia
  col mouse resta sul PC remoto.
- Ogni PC è anche un **nome per ssh**: `ssh casa` funziona da qualsiasi terminale, con le stesse porte.

## 2. Aggiungere un PC

Icona "PC remoti" → "Aggiungi un PC" (o `remote-pcs add`). Chiede:

1. **Come ci arrivi**: Twingate, Tailscale, WireGuard, un'altra VPN di NetworkManager o rete diretta
   (vedi [sotto](#4-come-ci-si-arriva)).
2. **Indirizzo**: nome, IP, `utente@nome`, `nome:porta` o `ssh://utente@nome:porta`. Con Tailscale acceso
   propone i PC della tua rete Tailscale.
3. **Utente** sul PC (di serie il tuo).
4. **Nome dell'icona**: diventa anche il nome per ssh (Casa → `casa`).
5. **Cifra davanti alle porte** (vedi [sotto](#3-porte-inoltrate)), o niente.

Poi prova a collegarsi. La prima volta ssh chiede di riconoscere il PC: rispondi `yes` se l'impronta è
quella del PC. Se il PC non conosce ancora la chiave di questo computer, la crea se manca
(`~/.ssh/id_ed25519`, la passphrase la scegli tu) e la copia con `ssh-copy-id`: chiede una volta la
password del PC. Se il PC accetta solo chiavi, stampa la riga da aggiungere al suo
`~/.ssh/authorized_keys` da un computer già autorizzato. Alla fine propone di scegliere le porte.

## 3. Porte inoltrate

Un server sul PC (per esempio un server di sviluppo sulla 9000) si apre qui, su `localhost`: lo usi dal
browser di questo computer. Le porte si aprono solo su `localhost` di qui: chi è nella tua rete non le
vede.

Il menu: `Ctrl+Alt+P` nella finestra del PC, oppure tasto destro sull'icona → "Porte inoltrate" (o
`remote-pcs ports PC`).

- **Scegli tra le porte aperte sul PC**: l'elenco lo legge dal PC, con il nome del programma; spazio per
  scegliere, invio per confermare.
- **Aggiungi una porta a mano**: porta sul PC e porta qui.
- **Togli una porta**.
- **Cifra davanti**.

Con la finestra del PC aperta una porta aggiunta o tolta cambia subito, senza ricollegarsi: la finestra è
la connessione principale di ssh e le richieste passano da lì. Chiusa la finestra si chiudono anche le
porte; la volta dopo si riaprono quelle salvate. Se all'apertura una porta è già occupata qui, la
finestra lo dice: su quella porta vedresti questo computer, non il PC.

**Numero qui.** Con la cifra davanti puoi tenere aperti più PC e i server di questo computer insieme:

| Porta sul PC | Senza cifra | Con la cifra 2 |
|---|---|---|
| 9000 | 9000 | 29000 |
| 5432 | 5432 | 25432 |
| 80 (sotto 1024) | 10080 | 20080 |
| 10000 e oltre | uguale | uguale |

La cifra va da 1 a 5. Le porte sotto 1024 diventano +10000 perché senza root non si aprono. Cambiando la
cifra, le porte che seguivano quella di prima passano alla nuova.

## 4. Come ci si arriva

| Collegamento | Prima di ssh | Indirizzo del PC |
|---|---|---|
| `twingate` | se Twingate non è online lo accende (`twingate start`) | quello della risorsa Twingate (per esempio `casa.internal`) |
| `tailscale` | se Tailscale è spento lo accende (`tailscale up`) | il nome del PC (MagicDNS) o il suo IP `100.x` |
| `wireguard` | accende la connessione WireGuard di NetworkManager scelta | l'IP del PC dentro la VPN (per esempio `10.0.0.2`) o il suo nome |
| `vpn` | accende un'altra VPN di NetworkManager (OpenVPN, quella del router, ...) | come sopra |
| `direct` | niente | nome o IP nella stessa rete (`192.168.1.20`, `casa.local`) o un IP pubblico |

Se il collegamento non riesce, la finestra dice cosa controllare (`twingate status`, `tailscale status`,
`nmcli connection show --active`); per i dettagli: `ssh -v casa`.

### Quale VPN

- **Twingate**: quello dell'accesso remoto della [guida](GUIDA.md#e-accesso-remoto-con-twingate). Il PC
  deve essere una risorsa nella tua rete Twingate.
- **Tailscale**: il più semplice tra i tuoi PC. Rispondi sì a Tailscale nella sezione `remote-access` su
  tutti e due (si installa dal repository ufficiale di Tailscale, con la chiave controllata
  dall'impronta), poi `./login.sh tailscale` (lancia `sudo tailscale up --operator=$USER`, l'accesso si fa
  nel browser). I PC si trovano per nome: niente porte aperte sul router, funziona anche senza IP
  pubblico. Per un PC che resta a casa, nella console di amministrazione di Tailscale disattiva la
  scadenza della chiave (key expiry).
- **WireGuard**: è il protocollo che Tailscale usa sotto. Da solo serve una porta aperta sul router di
  casa e un indirizzo raggiungibile da fuori (un IP pubblico, meglio con un nome DNS dinamico).
- **Il server VPN del router**: molti router di casa hanno un server WireGuard o OpenVPN già dentro; lo
  accendi dalla pagina del router e ti dà un file di configurazione. Con il collegamento `wireguard`,
  `remote-pcs` offre di importare in NetworkManager il file `.conf` di WireGuard ("Importa un file .conf
  di WireGuard"): la connessione importata si accende quando apri il PC, non a ogni avvio. Un file di
  OpenVPN lo importi tu nelle impostazioni di rete, poi scegli `vpn`.

## 5. Comandi

```bash
remote-pcs                         # menu: aggiungi o togli un PC, porte, elenco (l'icona "PC remoti")
remote-pcs add [INDIRIZZO]         # aggiunge un PC e la sua icona; senza indirizzo chiede tutto
    # --name NOME  --user UTENTE  --port PORTA_SSH  --via twingate|tailscale|wireguard|vpn|direct
    # --vpn CONNESSIONE (di NetworkManager)  --prefix 1-5  --no-test
remote-pcs remove PC               # toglie il PC e la sua icona (il PC non cambia)
remote-pcs list                    # i PC, come ci si arriva e le porte
remote-pcs connect PC              # quello che lanciano le icone: accende il collegamento, poi ssh
remote-pcs ports PC                # menu delle porte
remote-pcs ports PC list | add PORTA_SUL_PC [PORTA_QUI] | remove PORTA_QUI | prefix [1-5]
remote-pcs refresh                 # riscrive ssh, icone e file di kitty dall'elenco salvato
remote-pcs help
```

Per esempio: `remote-pcs add casa.internal --via twingate --name Casa`, poi
`remote-pcs ports casa add 9000`.

## 6. Dove vanno i file

| File | Cosa c'è |
|---|---|
| `~/.ssh/remote-pcs.conf` | un blocco `Host` per PC, con le porte; `~/.ssh/config` lo include in cima (`Include remote-pcs.conf`, aggiunto la prima volta, con una copia del file di prima accanto). Il resto di `~/.ssh/config` non si tocca; se lì c'è già un `Host` con lo stesso nome, valgono i valori di `remote-pcs`. |
| `~/.config/remote-pcs/` | l'elenco dei PC: un file per PC |
| `~/.local/share/applications/` | le icone: `remote-pcs.desktop` ("PC remoti") e `remote-pcs-<pc>.desktop` |
| `~/.config/kitty/remote-pcs.conf` (e due file `.py` accanto) | il kitty delle finestre dei PC |
| `~/.local/kitty.app/` | kitty, installato dal setup |
| `~/.cache/remote-pcs-images/`, sul PC remoto | le immagini incollate con `Ctrl+V` (quelle di oltre 7 giorni si cancellano) |

I file in `~/.ssh`, le icone e i file di kitty li scrive `remote-pcs`: per cambiare un PC usa i suoi
comandi; `remote-pcs refresh` li riscrive dall'elenco.

## 7. macOS

Su macOS lo strumento (`tools/remote-pcs-mac`) è il fratello di quello Ubuntu: **stessi comandi, stesso
`~/.ssh/remote-pcs.conf`, stesse porte e stessa cifra davanti**. Lo installa il profilo `postazione` di
`./mac/setup.sh` in `~/.local/bin/remote-pcs`; `./mac/update.sh` lo aggiorna e rifà icone e ssh. kitty
arriva da Homebrew (`brew install --cask kitty`), non da `~/.local/kitty.app`.

Cosa cambia rispetto a Ubuntu:

- **Le icone sono applicazioni `.app` in `~/Applications`**, trovabili da Spotlight (`Cmd+Spazio`),
  Launchpad e Finder: una app **"PC remoti"** (il menu) e una per ogni PC, con il nome che scegli.
  **Ogni clic apre una finestra nuova** (le finestre di uno stesso PC che restano aperte si sommano, non
  si sostituiscono).
- **Icona scegliibile**: all'`add` scegli un'icona tra una dozzina di icone native di macOS (iMac
  colorati, MacBook, Mac mini server, router); con lo skip te ne assegna una libera a caso. La cambi dopo
  dal menu "PC remoti" → "Cambia l'icona di un PC", o con `remote-pcs icon PC [chiave]`
  (`remote-pcs icons` le elenca; `--icon chiave` su `add`).
- **I menu si usano da terminale** (niente whiptail): scegli con i numeri. `Ctrl+Alt+P` nella finestra
  del PC apre lo stesso menu delle porte.
- **Collegamento / VPN**: Tailscale si accende dalla sua CLI (`tailscale up`); **Twingate e WireGuard su
  macOS sono app della barra dei menu**, senza CLI, quindi `remote-pcs` ti **ricorda** di accenderle ma
  non le avvia da solo. Non c'è il collegamento `vpn` di NetworkManager (è di Linux).
- **Chiavi ssh**: alla connessione `remote-pcs` carica la tua chiave nell'ssh-agent con il **portachiavi
  del Mac** (`ssh-add --apple-use-keychain`): se la passphrase è nel portachiavi entra in silenzio, se no
  la chiede una volta nella finestra e la salva. Alla prima connessione accetta la chiave host e, se il PC
  accetta la password, offre `ssh-copy-id`. Se il PC è **solo-chiavi** (password disattivata), aggiungi la
  riga di `~/.ssh/id_ed25519.pub` al suo `~/.ssh/authorized_keys` da un computer già autorizzato.
- **`Ctrl+V` con un'immagine**: prende l'immagine dagli appunti del Mac (uno screenshot) e la manda sul PC
  in `~/.cache/remote-pcs-images/`, incollandone il percorso (Claude Code la allega).
- **Cartelle del PC in Finder**: `remote-pcs mount <pc>` monta la home del PC come volume in
  `~/PC remoti/<Nome>` (menu "PC remoti" → "Apri le cartelle di un PC in Finder"); `remote-pcs umount <pc>`
  la smonta. Usa **sshfs** con **FUSE-T** (FUSE senza estensione kernel: niente approvazione kext né
  riavvio), con l'alias ssh del PC. Si installa una volta con `brew tap macos-fuse-t/homebrew-cask && brew
  install fuse-t fuse-t-sshfs`. Trascina la cartella montata nella barra laterale di Finder per tenerla a
  portata.

Dove vanno i file (le differenze):

| File | Cosa c'è |
|---|---|
| `~/Applications/*.app` | le icone: `PC remoti.app` (il menu) e una `<Nome>.app` per PC; ognuna ha `Contents/Resources/remote-pcs.id` (così `refresh` riconosce le sue senza toccare le altre app) |
| `~/.config/kitty/remote-pcs.conf` + `remote_pcs_paste.py` | il kitty delle finestre dei PC |

`~/.ssh/remote-pcs.conf` e `~/.config/remote-pcs/` sono uguali a Ubuntu. Per **togliere** tutto:
`rm ~/.local/bin/remote-pcs` e le `*.app` di remote-pcs in `~/Applications`.
