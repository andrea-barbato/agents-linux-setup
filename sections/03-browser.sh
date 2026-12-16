#!/bin/bash
# 03-browser.sh — (pc) Google Chrome dal repository ufficiale di Google; Firefox a scelta:
#   deb  dal repository ufficiale di Mozilla (packages.mozilla.org): piu' leggero dello snap, parte
#        prima, si aggiorna con apt. Se c'era lo snap, il profilo viene copiato prima di toglierlo.
#   snap quello di Ubuntu, com'e'. Solo se snap c'e': senza snap (tolto dalla sezione base, Mint, Debian)
#        non chiede e mette il deb.
# Su Linux Mint Firefox e' gia' un .deb (di Mint): lo lascia com'e'.
# Le funzioni di Firefox sono in lib/common.sh: le usa anche la sezione base prima di togliere snap.
# Chrome solo su PC amd64: Google non lo fa per arm64.
# Microsoft Edge on request (browser.edge, default no: a third browser, ~700 MB), amd64 only.
# Da sola: ./sections/03-browser.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

installa_chrome() {
    local v
    if [ "$ARCH" != amd64 ]; then
        info "Google Chrome only exists for amd64 (here $ARCH): skipping." "Google Chrome esiste solo per amd64 (qui $ARCH): salto."
        return 0
    fi
    if installato google-chrome-stable; then
        # il pacchetto di Chrome tiene aggiornato da solo il suo repository (google-chrome.sources)
        v="$(google-chrome --version 2>/dev/null)" || true
        ok "Google Chrome already installed: $v" "Google Chrome gia' installato: $v"
        return 0
    fi
    # Al primo giro il repository con la chiave di Google; il pacchetto, installandosi, lo converte nel
    # suo google-chrome.sources (con la sua chiave) e toglie questo file: nessuna riga doppia.
    if ! grep -rqs 'dl.google.com/linux/chrome' /etc/apt/sources.list /etc/apt/sources.list.d/; then
        aggiungi_repo google-chrome https://dl.google.com/linux/linux_signing_key.pub \
            https://dl.google.com/linux/chrome/deb/ stable main amd64
    fi
    installa_pacchetti google-chrome-stable
    ha google-chrome && ok "Google Chrome: $(google-chrome --version 2>/dev/null)"
    return 0
}

installa_edge() {
    if [ "$ARCH" != amd64 ]; then
        info "Microsoft Edge exists only for amd64: skipping." "Microsoft Edge esiste solo per amd64: salto."
        return 0
    fi
    if installato microsoft-edge-stable; then
        # come Chrome, il pacchetto tiene aggiornato da solo il suo repository
        ok "Microsoft Edge already installed" "Microsoft Edge gia' installato"
        return 0
    fi
    if ! grep -rqs 'packages.microsoft.com/repos/edge' /etc/apt/sources.list /etc/apt/sources.list.d/; then
        aggiungi_repo microsoft-edge https://packages.microsoft.com/keys/microsoft.asc https://packages.microsoft.com/repos/edge stable main amd64
    fi
    installa_pacchetti microsoft-edge-stable
}

installa_firefox() {
    local v
    if firefox_da_mozilla; then
        ok "Firefox already from the Mozilla repository" "Firefox gia' dal repository di Mozilla"
        return 0
    fi
    if firefox_deb_vero && ! firefox_snap; then
        v="$(dpkg-query -W -f='${Version}' firefox)" || true
        ok "Firefox already installed as a .deb ($v): leaving it" "Firefox gia' installato come .deb ($v): lo lascio"
        return 0
    fi
    if ! ha snap; then
        # senza snap non c'e' niente da scegliere
        firefox_mozilla
        return 0
    fi
    info "Firefox: the Mozilla .deb is lighter than the snap and updates with apt." \
         "Firefox: il .deb di Mozilla e' piu' leggero dello snap e si aggiorna con apt."
    chiedi_tra browser.firefox "Where should Firefox come from?" "Firefox da dove?" deb deb snap
    case "$RISPOSTA" in
        deb) firefox_mozilla ;;
        snap)
            if firefox_snap; then
                ok "Firefox stays a snap" "Firefox resta lo snap"
            elif [ "$SUDO_OK" = 1 ] && ha snap; then
                sudo snap install firefox
            else
                per_admin "sudo snap install firefox"
            fi ;;
    esac
}

sezione_browser() {
    local chrome firefox
    migra_scelte_programmi
    installa_chrome
    installa_firefox
    if [ "$ARCH" = amd64 ] && chiedi_sn browser.edge "Install Microsoft Edge too (a third browser, ~700 MB)?" \
        "Installare anche Microsoft Edge (un terzo browser, ~700 MB)?" "$(predef_voce - "$(presente01 microsoft-edge-stable)" 1 N)"; then
        installa_edge
    fi
    chrome="$(si_no "$(ha google-chrome && echo si || echo no)")"
    if firefox_da_mozilla; then firefox="$(t "Mozilla deb" "deb di Mozilla")"
    elif firefox_snap; then firefox=snap
    elif firefox_deb_vero; then firefox=deb
    else firefox="$(t no no)"
    fi
    annota "✅ browser: Chrome $chrome, Firefox $firefox, Edge $(si_no "$(installato microsoft-edge-stable && echo si || echo no)")"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_browser "$@"
fi
