# tmux: guida rapida

Italiano · [English](tmux.en.md)

La configurazione la scrive `tools/tmux.sh` (sezione `terminal` di `setup.sh`), rilanciabile quando
vuoi: installa tmux e i plugin, scrive `~/.tmux.conf` (la copia di prima resta accanto) e, se li scegli,
gli avvii automatici. Il nome della sessione di serie è `ufficio` (si cambia con `TMUX_SESSION=nome`).

## 1. Cosa fa la configurazione

- **Mouse**: clic per scegliere il pannello, trascinare i bordi per ridimensionare, rotella per scorrere.
- **Copia col mouse**: trascinando si seleziona con tmux (anche dove Claude Code e Codex catturano il
  mouse); al rilascio il testo è negli appunti del PC: incolli con `Ctrl+Shift+V` o con il clic centrale.
  Il testo arriva pulito: senza il margine che Claude e Codex lasciano a sinistra e senza spazi in fondo
  alle righe (il rientro del codice resta). Funziona con X11 e Wayland, anche nei pannelli aperti da ssh.
- **Intestazione sopra ogni pannello**: numero (evidenziato quello attivo), nome della chat (Claude Code e
  Codex lo scrivono nel titolo del terminale; in Claude si cambia con `/rename nome`) o il comando, e in
  grassetto la cartella. Con lo zoom le stesse informazioni sono nella barra in basso.
- **50000 righe** da rileggere per pannello (di serie 2000).
- **Salvataggio e ripristino** (plugin tmux-resurrect e tmux-continuum): vedi la sezione 5.

## 2. Avvii automatici (se scelti)

1. **Ogni terminale apre la sessione** (blocco `tmux autostart` alla fine del `~/.bashrc`, che lancia
   `~/.local/bin/tmux-ufficio`). Il primo terminale si aggancia; gli altri ricevono una **vista** propria
   (vedi «Più schermi»). Vale anche per ogni ssh.
2. **La sessione parte all'accensione**, anche senza accesso grafico, e **riparte da sola se cade**:
   servizio utente `tmux-ufficio.service` più il "linger" (i servizi dell'utente partono al boot).
3. **All'accesso grafico si apre il terminale** già collegato alla sessione
   (`~/.config/autostart/tmux-ufficio-terminal.desktop`).

Nello stesso blocco del `~/.bashrc`, dentro tmux, ogni pannello riprende `DISPLAY`, `XAUTHORITY`,
`WAYLAND_DISPLAY` e `SSH_AUTH_SOCK` dall'ultimo terminale agganciato, a ogni prompt e appena prima di ogni
comando: così anche i pannelli nati all'accensione aprono il browser (`gh auth login`, `az login`),
copiano negli appunti e usano la chiave ssh sbloccata dal desktop.

Per toglierli: cancella il blocco `tmux autostart` dal `~/.bashrc`;
`systemctl --user disable tmux-ufficio.service`; `rm ~/.config/autostart/tmux-ufficio-terminal.desktop`.

## 3. Finestre e pannelli

Tutte le scorciatoie iniziano con **`Ctrl+b`**, da rilasciare prima del tasto del comando.

| Tasti | Cosa fa |
|---|---|
| `Ctrl+b %` | divide il pannello in due colonne |
| `Ctrl+b "` | divide il pannello in due righe |
| `Ctrl+b Spazio` | cambia disposizione (ripetuto: affiancati, griglia, ...) |
| `Ctrl+b frecce` | passa al pannello vicino |
| `Ctrl+b z` | zoom: il pannello a tutto schermo, di nuovo per tornare alla griglia |
| `Ctrl+b c` | nuova finestra (compare in basso, nella barra) |
| `Ctrl+b 0`, `1`, ... | va alla finestra con quel numero |
| `Ctrl+b w` | elenco di sessioni, finestre e pannelli |
| `Ctrl+b !` | il pannello diventa una finestra sua |
| `Ctrl+b d` | si sgancia: la sessione resta viva |

### Copiare

- **Sul PC**: trascina col mouse; in basso compare «📋 Copiato». Per più righe di quelle visibili fai
  prima lo zoom. Tenendo premuto **`Shift`** usi invece la selezione del terminale (attraversa i pannelli
  vicini, poi `Ctrl+Shift+C`).
- **Da remoto (ssh)**: la selezione va negli appunti del PC a cui sei collegato e, con il codice OSC 52,
  anche al terminale da cui ti colleghi: arriva nei tuoi appunti se il programma lo accetta (Windows
  Terminal, iTerm2, WezTerm, kitty sì; GNOME Terminal no). Altrimenti usa la selezione del programma,
  di solito `Shift` + trascinamento. Sul telefono o sul tablet (per esempio Termius) usa la selezione
  dell'app.
- **Dalle icone dei PC remoti** (`remote-pcs`, finestre di kitty): la selezione arriva negli
  appunti del PC davanti a te; `Ctrl+V` con un'immagine negli appunti la manda sul PC remoto (vedi
  [remote-pcs.md](remote-pcs.md)).

### Rileggere più indietro

Nei pannelli con la shell basta la rotella. Claude Code disegna la conversazione da sé e si scorre dentro
Claude: rotella, `PgUp`/`PgDn`; `Ctrl+O` apre la trascrizione, con `/` per cercare.

### Più schermi (una vista per terminale)

Il primo terminale si aggancia a `ufficio`; ogni terminale in più (un secondo monitor, un tablet mentre il
PC ha già un terminale aperto) riceve una **vista**: `ufficio-2`, `ufficio-3`, ... (nome in basso a
sinistra).

- Le viste hanno le stesse finestre e gli stessi pannelli: Claude, Codex e i server girano una volta sola.
- Ogni vista sceglie la sua finestra; una vista nuova parte su una finestra che nessun altro terminale
  sta guardando e, se non ce n'è, ne crea una (che poi resta).
- Lo zoom vale per finestra, non per schermo: per vedere pannelli diversi su schermi diversi metti i
  pannelli in finestre diverse (`Ctrl+b !`; per riportarlo nella griglia: `Ctrl+b :` e
  `join-pane -s :1`, dove 1 è la finestra da riassorbire).
- Chiudendo il terminale la vista sparisce; finestre e programmi restano. Per vedere esattamente lo
  schermo del PC: `Ctrl+b d` e poi `tmux attach -t ufficio`.

## 4. Chiudere

- **Sganciarsi**: `Ctrl+b d`, oppure chiudere la finestra del terminale: non si perde niente.
- **Chiudere un pannello**: `exit` o `Ctrl+d` nel pannello.
- **Chiudere tutto**: `tmux kill-session -t ufficio` (chiude tutti i programmi dentro). Al prossimo avvio
  torna l'ultima griglia salvata, a meno di bloccare il ripristino (sotto).

## 5. Salvataggio e ripristino

- **tmux-resurrect** salva su disco sessioni, finestre, pannelli con le dimensioni, la cartella di ognuno
  e il testo che si vedeva; **tmux-continuum** salva da solo ogni 15 minuti e ripristina l'ultimo
  salvataggio quando tmux riparte.
- **Claude e Codex** si riaprono da soli nei loro pannelli, con la scelta della conversazione
  (`claude --resume`, `codex resume`). I server lanciati a mano (per esempio `pnpm dev`) vanno rilanciati.
- **Allo spegnimento** (se il setup aveva sudo) il servizio di sistema `tmux-save-at-shutdown-<utente>`
  salva la griglia prima che si chiuda qualsiasi pannello. Se un pannello è già chiuso non salva: resta
  buono l'ultimo salvataggio automatico.
- **Salvare subito**: `Ctrl+b Ctrl+s`. **Ripristinare a mano**: `Ctrl+b Ctrl+r`.
- **Ripartire da zero**: `touch ~/tmux_no_auto_restore` prima di riavviare; `rm ~/tmux_no_auto_restore`
  per riattivare il ripristino.
- I salvataggi sono in `~/.local/share/tmux/resurrect/` (`last` è l'ultimo). Il testo dei pannelli finisce
  in `pane_contents.tar.gz`: se in un terminale compare una password o un token, finisce anche lì.
- Stato e log del servizio: `systemctl --user status tmux-ufficio` · `journalctl --user -u tmux-ufficio`.
