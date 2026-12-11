#!/bin/bash
# 03-browser.sh — (pc) Google Chrome dal repository ufficiale di Google; Firefox a scelta:
#   deb  dal repository ufficiale di Mozilla (packages.mozilla.org): piu' leggero dello snap, parte
#        prima, si aggiorna con apt. Se c'era lo snap, il profilo viene copiato prima di toglierlo.
#   snap quello di Ubuntu, com'e'.
# Su Linux Mint Firefox e' gia' un .deb (di Mint): lo lascia com'e'.
# Chrome solo su PC amd64: Google non lo fa per arm64.
# Da sola: ./sections/03-browser.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# impronta della chiave di packages.mozilla.org, dalle istruzioni di Mozilla
MOZILLA_IMPRONTA=35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3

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

firefox_snap() { ha snap && snap list firefox >/dev/null 2>&1; }
firefox_da_mozilla() { LC_ALL=C apt-cache policy firefox 2>/dev/null | grep -A1 '^\s*\*\*\*' | grep packages.mozilla.org >/dev/null; }
firefox_deb_vero() { installato firefox && ! LC_ALL=C dpkg-query -W -f='${Version}' firefox 2>/dev/null | grep snap >/dev/null; }

firefox_mozilla() {
    local pin=/etc/apt/preferences.d/mozilla v
    aggiungi_repo mozilla https://packages.mozilla.org/apt/repo-signing-key.gpg \
        https://packages.mozilla.org/apt mozilla main "" "$MOZILLA_IMPRONTA"
    if [ "$SUDO_OK" != 1 ]; then
        return 0
    fi
    # il firefox di Mozilla vince sul pacchetto di Ubuntu che installa lo snap
    printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > "$STATO_DIR/pin"
    if ! cmp -s "$STATO_DIR/pin" "$pin"; then
        sudo install -m 0644 "$STATO_DIR/pin" "$pin"
    fi
    if firefox_snap; then
        # il profilo dello snap passa al deb (segnalibri, password, estensioni)
        if [ -d "$HOME/snap/firefox/common/.mozilla/firefox" ] && [ ! -d "$HOME/.mozilla/firefox" ]; then
            mkdir -p "$HOME/.mozilla"
            cp -a "$HOME/snap/firefox/common/.mozilla/firefox" "$HOME/.mozilla/"
            ok "Firefox profile copied from the snap to ~/.mozilla/firefox (the original stays in ~/snap/firefox)" \
               "Profilo di Firefox copiato dallo snap in ~/.mozilla/firefox (l'originale resta in ~/snap/firefox)"
        fi
        pkill -x firefox 2>/dev/null || true
        passo "Removing the Firefox snap" "Tolgo lo snap di Firefox"
        sudo snap remove firefox
    fi
    apt_update
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --allow-downgrades firefox
    case "${LANG:-}" in it_*) installa_se_esistono firefox-l10n-it ;; esac
    v="$(firefox --version 2>/dev/null)" || true
    ok "Firefox from the Mozilla repository: $v" "Firefox dal repository di Mozilla: $v"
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
    installa_chrome
    installa_firefox
    chrome="$(si_no "$(ha google-chrome && echo si || echo no)")"
    if firefox_da_mozilla; then firefox="$(t "Mozilla deb" "deb di Mozilla")"
    elif firefox_snap; then firefox=snap
    elif firefox_deb_vero; then firefox=deb
    else firefox="$(t no no)"
    fi
    annota "✅ browser: Chrome $chrome, Firefox $firefox"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_browser "$@"
fi
