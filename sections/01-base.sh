#!/bin/bash
# 01-base.sh — aggiornamenti di sistema, strumenti di base, GitHub CLI dal repository ufficiale e,
# sulle LTS, il kernel HWE (piu' recente, per l'hardware nuovo) se lo vuoi.
# Senza sudo: gh dalla release ufficiale in ~/.local/bin (checksum verificato), il resto all'admin.
# Da sola: ./sections/01-base.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PACCHETTI_BASE=(git curl wget ca-certificates gnupg jq rsync zip unzip tree build-essential tmux btop
    openssh-client python3)

# gh nella home dalla release ufficiale di GitHub, con il controllo del checksum (come config_ai_shed)
gh_nella_home() {
    local ver arch d a
    case "$ARCH" in amd64|arm64) arch="$ARCH" ;; *) avviso "gh: architecture $ARCH not supported" "gh: architettura $ARCH non prevista"; return 0 ;; esac
    # niente "| head" con pipefail: chiudendo prima del tempo farebbe fallire chi scrive
    ver="$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')"
    ver="${ver%%$'\n'*}"
    [ -n "$ver" ] || { avviso "gh: cannot find the latest version" "gh: non trovo l'ultima versione"; return 0; }
    if ha gh && gh --version | grep "gh version $ver " >/dev/null; then
        ok "gh $ver already installed" "gh $ver gia' presente"
        return 0
    fi
    a="gh_${ver}_linux_${arch}"
    d="$(mktemp -d)"
    passo "gh $ver in ~/.local/bin (official release)" "gh $ver in ~/.local/bin (release ufficiale)"
    curl -fsSL -o "$d/$a.tar.gz" "https://github.com/cli/cli/releases/download/v$ver/$a.tar.gz"
    curl -fsSL -o "$d/sums.txt" "https://github.com/cli/cli/releases/download/v$ver/gh_${ver}_checksums.txt"
    (cd "$d" && grep " $a.tar.gz\$" sums.txt | sha256sum -c - >/dev/null) || { rm -rf "$d"; muori "gh checksum not valid" "checksum di gh non valido"; }
    tar -C "$d" -xzf "$d/$a.tar.gz"
    install -m 0755 "$d/$a/bin/gh" "$HOME/.local/bin/gh"
    rm -rf "$d"
    ok "gh $ver in ~/.local/bin"
}

gh_ufficiale() {
    if [ "$SUDO_OK" != 1 ]; then
        ha gh && [[ "$(command -v gh)" != "$HOME/.local/bin/gh" ]] && { ok "gh: $(gh --version | head -1)"; return 0; }
        gh_nella_home
        return 0
    fi
    # https://github.com/cli/cli/blob/trunk/docs/install_linux.md — quello di Ubuntu e' vecchio
    aggiungi_repo githubcli https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        https://cli.github.com/packages stable main "$ARCH"
    # anche se c'e' gia' quello di Ubuntu: apt lo porta alla versione del repository di GitHub
    apt_update
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q gh
    ok "gh: $(gh --version | head -1)"
}

kernel_hwe() {
    local meta="linux-generic-hwe-$BASE_VERSIONE" k
    [ "$BASE_LTS" = 1 ] || return 0
    [ "$SUDO_OK" = 1 ] || return 0
    if installato "$meta"; then
        ok "HWE kernel already installed ($meta)" "Kernel HWE gia' installato ($meta)"
        return 0
    fi
    if ! esiste_pacchetto "$meta"; then
        k="$(uname -r)"
        info "No HWE kernel for $BASE_VERSIONE (yet): keeping the standard one, $k." \
             "Nessun kernel HWE per la $BASE_VERSIONE (per ora): resta quello di serie, $k."
        return 0
    fi
    info "HWE kernel: a newer kernel version, supported by Ubuntu, useful with new hardware." \
         "Kernel HWE: versione piu' recente del kernel, supportata da Ubuntu, utile con hardware nuovo."
    if chiedi_sn base.hwe "Install the HWE kernel ($meta)?" "Installare il kernel HWE ($meta)?" N; then
        installa_pacchetti "$meta"
        da_fare "Reboot to use the HWE kernel" "Riavvia per usare il kernel HWE"
    fi
}

sezione_base() {
    local v
    assicura_local_bin_nel_path
    if [ "$SUDO_OK" = 1 ]; then
        passo "System update (stays on the same release)" "Aggiornamento del sistema (resta sulla stessa versione)"
        apt_update
        sudo env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q \
            -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
    else
        per_admin "sudo apt update && sudo apt full-upgrade -y"
    fi
    local pacchetti=("${PACCHETTI_BASE[@]}")
    [ "$RUOLO" = pc ] && pacchetti+=(xclip)
    installa_pacchetti "${pacchetti[@]}"
    gh_ufficiale
    kernel_hwe
    v="$(gh --version 2>/dev/null | head -1 | awk '{print $3}')" || true
    annota "✅ base: $([ "$SUDO_OK" = 1 ] && echo 'system updated, ')basic tools, gh $v" \
           "✅ base: $([ "$SUDO_OK" = 1 ] && echo 'sistema aggiornato, ')strumenti di base, gh $v"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_base "$@"
fi
