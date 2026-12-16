#!/bin/bash
# 08-programs.sh — programs in groups: one question per group, then a list to tick (every item saved
# as programmi.<group>.<item>). Node LTS with nvm + pnpm/yarn (corepack) always: the agents need it.
#   sviluppo   Docker CE (Docker repository) and docker group, Python (pipx, venv); on the pc also
#              VS Code (Microsoft repository)
#   database   PostgreSQL client (PGDG repository); on the pc also pgAdmin (pgAdmin repository)
#   cloud      Azure CLI (Microsoft repository), Azure Functions Core Tools (npm), kubectl (pkgs.k8s.io)
#   ufficio    (pc) LibreOffice (apt) or OnlyOffice (Flathub); VLC, CopyQ, Timeshift (apt)
#   discord    (pc) Discord from Flathub
#   api        (pc) Bruno (Flathub, default) or Postman (Flathub)
# On a light PC (8 GB or less, or an HDD) VS Code and the Flathub apps start unticked. Unticking
# something already installed does not remove it. Microsoft Edge is in the browser section.
# Sul server solo gli strumenti da terminale. Senza sudo: Node, Functions Core Tools e kubectl nella
# home, il resto all'admin.
# Da sola: ./sections/08-programs.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

MICROSOFT_CHIAVE=https://packages.microsoft.com/keys/microsoft.asc

# ---------- sviluppo ----------
installa_docker() {
    local suite v
    if ha docker; then
        v="$(docker --version 2>/dev/null)" || true
        ok "Docker already installed: $v" "Docker gia' installato: $v"
    else
        # https://docs.docker.com/engine/install/ubuntu/ — la versione di Ubuntu alla base (UBUNTU_CODENAME)
        if suite="$(prima_suite_disponibile https://download.docker.com/linux/ubuntu "$BASE_CODENAME")"; then
            aggiungi_repo docker https://download.docker.com/linux/ubuntu/gpg \
                https://download.docker.com/linux/ubuntu "$suite" stable "$ARCH"
            installa_pacchetti docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
        else
            info "Docker has no repository for $BASE_CODENAME yet: using the Ubuntu package (docker.io)." \
                 "Docker non ha ancora un repository per $BASE_CODENAME: uso il pacchetto di Ubuntu (docker.io)."
            installa_se_esistono docker.io docker-compose-v2 docker-buildx
        fi
        ha docker && ok "Docker: $(docker --version 2>/dev/null)"
    fi
    if ! id -nG "$USER" | grep -w docker >/dev/null; then
        if [ "$SUDO_OK" = 1 ] && getent group docker >/dev/null; then
            sudo usermod -aG docker "$USER"
            da_fare "Log out and back in (or reboot) to use docker without sudo (docker group)" \
                    "Esci e rientra (o riavvia) per usare docker senza sudo (gruppo docker)"
        elif [ "$SUDO_OK" != 1 ]; then
            per_admin "sudo usermod -aG docker $USER"
        fi
    fi
    return 0
}

installa_node_e_gestori() {
    local v
    assicura_node
    # Corepack porta pnpm e yarn nella versione che chiede ogni progetto. Da Node 25 non e' piu'
    # incluso: in quel caso arriva da npm.
    if ! ha corepack; then
        passo "npm install -g corepack"
        npm install -g --silent corepack >/dev/null
    fi
    corepack enable
    v="$(corepack --version)" || true
    ok "pnpm and yarn with corepack ($v)" "pnpm e yarn con corepack ($v)"
}

installa_python() {
    installa_se_esistono python3-venv python3-pip pipx
    ha pipx && ok "Python: $(python3 --version), pipx $(pipx --version 2>/dev/null)"
    return 0
}

installa_psql() {
    local suite v
    if ha psql; then
        v="$(psql --version)" || true
        ok "PostgreSQL client already there: $v" "Client PostgreSQL gia' presente: $v"
        return 0
    fi
    if [ "$SUDO_OK" = 1 ] && ! repo_configurato https://apt.postgresql.org/pub/repos/apt; then
        # https://www.postgresql.org/download/linux/ubuntu/ — l'ultima versione, non quella di Ubuntu
        if suite="$(prima_suite_disponibile https://apt.postgresql.org/pub/repos/apt "$BASE_CODENAME-pgdg")"; then
            aggiungi_repo pgdg https://www.postgresql.org/media/keys/ACCC4CF8.asc \
                https://apt.postgresql.org/pub/repos/apt "$suite" main "$ARCH"
        else
            info "The PostgreSQL repository does not have $BASE_CODENAME yet: using the Ubuntu client." \
                 "Il repository di PostgreSQL non ha ancora $BASE_CODENAME: uso il client di Ubuntu."
        fi
    fi
    installa_pacchetti postgresql-client
    if ha psql; then
        v="$(psql --version)" || true
        ok "PostgreSQL client: $v" "Client PostgreSQL: $v"
    fi
    return 0
}

installa_vscode() {
    local v
    if ha code; then
        v="$(code --version 2>/dev/null | head -1)" || true
        ok "VS Code already installed: $v" "VS Code gia' installato: $v"
        return 0
    fi
    if [ "$SUDO_OK" = 1 ]; then
        # il repository lo mettiamo noi: il pacchetto non deve aggiungerne un secondo
        echo "code code/add-microsoft-repo boolean false" | sudo debconf-set-selections
    fi
    # https://code.visualstudio.com/docs/setup/linux
    aggiungi_repo vscode "$MICROSOFT_CHIAVE" https://packages.microsoft.com/repos/code stable main "$ARCH"
    installa_pacchetti code
    ha code && ok "VS Code: $(code --version 2>/dev/null | head -1)"
    return 0
}

gruppo_sviluppo() {
    local voci=()
    chiedi_sn programmi.sviluppo "Install development tools (Docker, Python, VS Code)?" \
        "Installare strumenti di sviluppo (Docker, Python, VS Code)?" S || return 0
    voci+=("docker|Docker (containers)|Docker (container)|$(predef_voce programmi.sviluppo "$(presente01 docker)" 0 S)")
    voci+=("python|Python: pipx, venv|Python: pipx, venv|$(predef_voce programmi.sviluppo "$(presente01 pipx)" 0 S)")
    [ "$RUOLO" = pc ] && voci+=("vscode|VS Code (~1 GB, heavy on little RAM)|VS Code (~1 GB, pesante con poca RAM)|$(predef_voce programmi.sviluppo "$(presente01 code)" 1 S)")
    chiedi_lista programmi.sviluppo "Development: what to install?" "Sviluppo: cosa installare?" "${voci[@]}"
    in_lista docker && installa_docker
    in_lista python && installa_python
    in_lista vscode && installa_vscode
    annota "✅ programs: development (${LISTA_SI[*]:-none})" "✅ programmi: sviluppo (${LISTA_SI[*]:-nessuno})"
}

gruppo_database() {
    local voci=()
    chiedi_sn programmi.database "Install the PostgreSQL tools (psql, pgAdmin)?" \
        "Installare gli strumenti per PostgreSQL (psql, pgAdmin)?" S || return 0
    voci+=("psql|PostgreSQL client (psql)|client PostgreSQL (psql)|$(predef_voce programmi.sviluppo "$(presente01 psql)" 0 S)")
    [ "$RUOLO" = pc ] && voci+=("pgadmin|pgAdmin|pgAdmin|$(predef_voce - "$(presente01 pgadmin4-desktop)" 0 S)")
    chiedi_lista programmi.database "PostgreSQL: what to install?" "PostgreSQL: cosa installare?" "${voci[@]}"
    in_lista psql && installa_psql
    in_lista pgadmin && installa_pgadmin
    annota "✅ programs: PostgreSQL (${LISTA_SI[*]:-none})" "✅ programmi: PostgreSQL (${LISTA_SI[*]:-nessuno})"
}

# ---------- cloud: Azure and Kubernetes ----------
installa_azure_cli() {
    local suite v
    if ha az; then
        v="$(az version --query '"azure-cli"' -o tsv 2>/dev/null)" || true
        ok "Azure CLI already installed: $v" "Azure CLI gia' installata: $v"
        return 0
    fi
    # https://learn.microsoft.com/cli/azure/install-azure-cli-linux?pivots=apt — se la versione nuova non c'e'
    # ancora, quella della LTS precedente
    suite="$(prima_suite_disponibile https://packages.microsoft.com/repos/azure-cli "$BASE_CODENAME" noble jammy)" \
        || { avviso "Azure CLI: no suitable repository." "Azure CLI: nessun repository adatto."; return 0; }
    aggiungi_repo azure-cli "$MICROSOFT_CHIAVE" https://packages.microsoft.com/repos/azure-cli "$suite" main "$ARCH"
    installa_pacchetti azure-cli
    ha az && ok "Azure CLI installed" "Azure CLI installata"
    return 0
}

installa_func() {
    local v
    if ha func; then
        v="$(func --version 2>/dev/null)" || true
        ok "Azure Functions Core Tools already there: $v" "Azure Functions Core Tools gia' presenti: $v"
        return 0
    fi
    # con npm nella home (Node di nvm): niente repository in piu' e niente sudo
    assicura_node
    passo "npm install -g azure-functions-core-tools@4"
    if npm install -g --silent azure-functions-core-tools@4 >/dev/null 2>&1 && ha func; then
        ok "Azure Functions Core Tools: $(func --version 2>/dev/null)"
    else
        avviso "Azure Functions Core Tools not installed: https://learn.microsoft.com/azure/azure-functions/functions-run-local" \
               "Azure Functions Core Tools non installati: https://learn.microsoft.com/azure/azure-functions/functions-run-local"
    fi
}

kubectl_nella_home() {
    local ver d
    case "$ARCH" in amd64|arm64) ;; *) avviso "kubectl: architecture $ARCH not supported" "kubectl: architettura $ARCH non prevista"; return 0 ;; esac
    ver="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
    d="$(mktemp -d)"
    passo "kubectl $ver in ~/.local/bin (official binary, checksum verified)" "kubectl $ver in ~/.local/bin (binario ufficiale, checksum verificato)"
    curl -fsSL -o "$d/kubectl" "https://dl.k8s.io/release/$ver/bin/linux/$ARCH/kubectl"
    curl -fsSL -o "$d/kubectl.sha256" "https://dl.k8s.io/release/$ver/bin/linux/$ARCH/kubectl.sha256"
    (cd "$d" && echo "$(cat kubectl.sha256)  kubectl" | sha256sum -c - >/dev/null) || { rm -rf "$d"; muori "kubectl checksum not valid" "checksum di kubectl non valido"; }
    install -m 0755 "$d/kubectl" "$HOME/.local/bin/kubectl"
    rm -rf "$d"
}

installa_kubectl() {
    local minor v
    if ha kubectl; then
        v="$(kubectl version --client 2>/dev/null | head -1)" || true
        ok "kubectl already there: $v" "kubectl gia' presente: $v"
        return 0
    fi
    if [ "$SUDO_OK" != 1 ]; then
        kubectl_nella_home
        return 0
    fi
    # https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/ — un repository per versione minore.
    # Se ce n'e' gia' uno (anche di un'altra versione) resta quello.
    if ! grep -rqs 'pkgs.k8s.io' /etc/apt/sources.list /etc/apt/sources.list.d/; then
        minor="$(curl -fsSL https://dl.k8s.io/release/stable.txt | grep -oE '^v[0-9]+\.[0-9]+')"
        [ -n "$minor" ] || { avviso "kubectl: cannot find the latest version" "kubectl: non trovo l'ultima versione"; return 0; }
        aggiungi_repo kubernetes "https://pkgs.k8s.io/core:/stable:/$minor/deb/Release.key" \
            "https://pkgs.k8s.io/core:/stable:/$minor/deb/" / ""
    fi
    installa_pacchetti kubectl
    ha kubectl && ok "kubectl: $(kubectl version --client 2>/dev/null | head -1)"
    return 0
}

installa_pgadmin() {
    local suite
    if installato pgadmin4-desktop || installato pgadmin4; then
        ok "pgAdmin already installed" "pgAdmin gia' installato"
        return 0
    fi
    # https://www.pgadmin.org/download/pgadmin-4-apt/ — un repository per versione di Ubuntu
    if ! suite="$(prima_suite_disponibile https://ftp.postgresql.org/pub/pgadmin/pgadmin4/apt/"$BASE_CODENAME" pgadmin4)"; then
        info "pgAdmin does not have $BASE_CODENAME yet: using the 24.04 (noble) repository." \
             "pgAdmin non ha ancora $BASE_CODENAME: uso il repository della 24.04 (noble)."
        suite=noble
    else
        suite="$BASE_CODENAME"
    fi
    aggiungi_repo pgadmin4 https://www.pgadmin.org/static/packages_pgadmin_org.pub \
        "https://ftp.postgresql.org/pub/pgadmin/pgadmin4/apt/$suite" pgadmin4 main
    installa_pacchetti pgadmin4-desktop
}

gruppo_cloud() {
    local voci=()
    chiedi_sn programmi.cloud "Install the tools for Azure and Kubernetes?" "Installare gli strumenti per Azure e Kubernetes?" N || return 0
    voci+=("az|Azure CLI|Azure CLI|$(predef_voce programmi.microsoft "$(presente01 az)" 0 S)")
    voci+=("func|Azure Functions Core Tools|Azure Functions Core Tools|$(predef_voce programmi.microsoft "$(presente01 func)" 0 S)")
    voci+=("kubectl|kubectl (Kubernetes)|kubectl (Kubernetes)|$(predef_voce programmi.microsoft "$(presente01 kubectl)" 0 S)")
    chiedi_lista programmi.cloud "Azure and Kubernetes: what to install?" "Azure e Kubernetes: cosa installare?" "${voci[@]}"
    in_lista az && installa_azure_cli
    in_lista func && installa_func
    in_lista kubectl && installa_kubectl
    annota "✅ programs: cloud (${LISTA_SI[*]:-none})" "✅ programmi: cloud (${LISTA_SI[*]:-nessuno})"
}

# ---------- ufficio e media (pc) ----------
gruppo_ufficio() {
    info "Office and media: office suite, VLC, CopyQ (clipboard history), Timeshift (system snapshots)." \
         "Ufficio e media: suite per ufficio, VLC, CopyQ (cronologia degli appunti), Timeshift (istantanee del sistema)."
    local voci=() suite
    chiedi_sn programmi.ufficio "Install the office and media programs?" "Installare i programmi per ufficio e media?" S || return 0
    # "nessuna" delle versioni in italiano → none
    if [ "$(scelta programmi.ufficio.suite)" = nessuna ]; then salva_scelta programmi.ufficio.suite none; fi
    chiedi_tra programmi.ufficio.suite "Office suite?" "Suite per ufficio?" libreoffice libreoffice onlyoffice none
    case "$RISPOSTA" in
        libreoffice)
            installa_pacchetti libreoffice
            case "${LANG:-}" in it_*) installa_se_esistono libreoffice-l10n-it libreoffice-help-it ;; esac ;;
        onlyoffice)
            installa_flatpak org.onlyoffice.desktopeditors "OnlyOffice" ;;
    esac
    suite="$RISPOSTA"
    voci+=("vlc|VLC (video and music)|VLC (video e musica)|$(predef_voce programmi.ufficio "$(presente01 vlc)" 0 S)")
    voci+=("copyq|CopyQ (clipboard history)|CopyQ (cronologia degli appunti)|$(predef_voce programmi.ufficio "$(presente01 copyq)" 0 S)")
    voci+=("timeshift|Timeshift (system snapshots)|Timeshift (istantanee del sistema)|$(predef_voce programmi.ufficio "$(presente01 timeshift)" 0 S)")
    chiedi_lista programmi.ufficio "Office and media: what else?" "Ufficio e media: cos'altro?" "${voci[@]}"
    local p pacchetti=()
    for p in vlc copyq timeshift; do in_lista "$p" && pacchetti+=("$p"); done
    [ "${#pacchetti[@]}" -eq 0 ] || installa_se_esistono "${pacchetti[@]}"
    annota "✅ programs: office ($suite), ${LISTA_SI[*]:-}" "✅ programmi: ufficio ($suite), ${LISTA_SI[*]:-}"
}

gruppo_discord() {
    if installato discord || { ha snap && snap list discord >/dev/null 2>&1; }; then
        ok "Discord already installed (outside Flathub): leaving it" "Discord gia' installato (fuori da Flathub): lo lascio"
        return 0
    fi
    chiedi_sn programmi.discord "Install Discord (Flathub)?" "Installare Discord (Flathub)?" \
        "$(predef_voce - "$(flatpak info com.discordapp.Discord >/dev/null 2>&1 && echo 1 || echo 0)" 1 S)" || return 0
    installa_flatpak com.discordapp.Discord "Discord"
    annota "✅ programs: Discord (Flathub)" "✅ programmi: Discord (Flathub)"
}

gruppo_api() {
    info "Clients to try APIs: Bruno (open source, collections as text files in the repository) or Postman." \
         "Client per provare le API: Bruno (open source, collezioni in file di testo nel repository) o Postman."
    # "nessuno" delle versioni in italiano → none
    if [ "$(scelta programmi.api)" = nessuno ]; then salva_scelta programmi.api none; fi
    local def=bruno
    # light PC: no Flathub app by default (Flatpak and its runtimes take several GB)
    pc_leggero && def=none
    chiedi_tra programmi.api "API client?" "Client per le API?" "$def" bruno postman none
    case "$RISPOSTA" in
        bruno) installa_flatpak com.usebruno.Bruno "Bruno" ;;
        postman) installa_flatpak com.getpostman.Postman "Postman" ;;
        *) return 0 ;;
    esac
    annota "✅ $(t programs programmi): $RISPOSTA (Flathub)"
}

sezione_programs() {
    local flatpak_prima=0
    ha flatpak && flatpak_prima=1
    migra_scelte_programmi
    if pc_leggero; then
        info "Light PC (8 GB of RAM or less, or an HDD): the heavy programs start unticked." \
             "PC leggero (8 GB di RAM o meno, o un HDD): i programmi pesanti partono non spuntati."
    fi
    # Node always: Codex and the other agents need it, and pnpm/yarn come with it
    installa_node_e_gestori
    gruppo_sviluppo
    gruppo_database
    gruppo_cloud
    if [ "$RUOLO" = pc ]; then
        gruppo_ufficio
        gruppo_discord
        gruppo_api
    fi
    if [ "$flatpak_prima" = 0 ] && ha flatpak; then
        da_fare "Log out and back in: the Flathub apps show up in the menu from the next login" \
                "Esci e rientra: le app di Flathub compaiono nel menu dal prossimo accesso"
    fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_programs "$@"
fi
