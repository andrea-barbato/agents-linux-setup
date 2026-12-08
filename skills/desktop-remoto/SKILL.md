---
name: desktop-remoto
description: Accende e spegne il desktop remoto (XFCE su VNC, solo 127.0.0.1) di un server senza schermo. Usala quando un compito ha bisogno di un browser "con la finestra" su questo PC, per esempio un test end-to-end che non gira headless o l'accesso all'estensione Claude in Chrome; non serve per i test headless ne' per xvfb-run.
---

# Desktop remoto (server senza schermo)

Su questo PC c'e' un desktop leggero (XFCE, Google Chrome) che resta **spento** finche' non serve.
Lo gestisce il comando `desktop-remoto` (in `~/.local/bin`, niente sudo):

```bash
desktop-remoto stato          # acceso o spento, e come collegarsi
desktop-remoto on             # accende (si spegne da solo dopo 8 ore; --ore N per cambiare)
desktop-remoto off            # spegne
```

Lo schermo e' `:5` (porta 5905, solo su 127.0.0.1). Con il desktop acceso, un programma grafico lanciato
da un terminale va li' con `DISPLAY=:5`, per esempio `DISPLAY=:5 google-chrome &`.

## Quando accenderlo

- Una prova con il browser che deve girare con la finestra (headed): estensioni, finestre di accesso,
  un problema che si vede solo con il browser vero.
- Fare l'accesso all'estensione Claude in Chrome o a un sito che chiede un login interattivo: la persona
  si collega con un client VNC e completa lei l'accesso. Le password non le scrivi tu.

## Quando NON serve

- La maggior parte dei test end-to-end gira headless (Playwright e Puppeteer lo fanno di serie): niente
  desktop.
- Un programma che vuole uno schermo ma nessuno deve guardarlo: `xvfb-run -a comando` (schermo virtuale
  che sparisce alla fine del comando).

## Regole

1. Prima `desktop-remoto stato`. Se e' gia' acceso lo sta usando qualcuno: usalo, ma non spegnerlo tu.
2. Se l'hai acceso tu, **spegnilo appena hai finito** con `desktop-remoto off`, anche se il compito
   fallisce. Lascia acceso solo se la persona deve ancora collegarsi, e diglielo.
3. Se manca la password (`desktop-remoto stato` lo dice), non sceglierla tu: chiedi alla persona di
   lanciare `desktop-remoto password` in un terminale.
4. Se la persona deve guardare o cliccare, riporta le istruzioni di collegamento stampate da
   `desktop-remoto on` (tunnel ssh attraverso Twingate, poi un client VNC come Remmina).
