# Containerizzazione di DSH dalla sorgente

Data: 2026-12-28  
Stato: approvato

## Intent

Creare un'immagine Docker di DeepSeek Harness (`dsh`) costruita dalla sorgente del repository `deepseek-ai/deepseek-harness`, con una Web UI utilizzabile e con configurazione, profili e plugin persistenti quando i container vengono ricreati.

## Goals

- Build dell'immagine dalla sorgente GitHub, con una revisione del commit pinneata per reproducibilità.
- Avvio del profilo `web` sulla porta `3080`.
- Persistenza dell'intero `$DSH_HOME`, inclusi profili, `node_modules` dei plugin, lockfile, credenziali locali e sessioni.
- Persistenza separata di `$DSH_AGENTS_HOME` per skills e configurazione condivisa degli agent.
- Installazione dei plugin dentro il container tramite il profilo, senza perderli al recreation del container.
- Mount di una cartella di lavoro host per poter lavorare sui progetti dell'utente.
- Runtime non-root e nessun segreto incorporato nell'immagine.

## Non-goals

- Non containerizzare l'applicativo Electron/Desktop.
- Non configurare una pubblicazione pubblica o un reverse proxy nel primo deliverable.
- Non supportare inizialmente più architetture; il target di sviluppo è Linux x86_64.
- Non modificare il codice upstream di DSH.
- Non includere API key, token o altri segreti nel repository o nell'immagine.

## Evidenze e vincoli verificati

- Il repository usa Node `^24.22.3 || >=26.13.1` e pnpm `11.28.5` come package manager.
- La build di produzione richiede artefatti generati con `pnpm run build`.
- `$DSH_HOME` ha precedenza su `$DSH_HOME` come variabile d'ambiente e, in assenza, usa `~/.dsh`; i profili sono in `$DSH_HOME/profiles/<nome>`.
- Un profilo contiene `package.json`, `cordis.patch.yml`, dipendenze pnpm e `node_modules`: montare solo `cordis.patch.yml` non preserverebbe i plugin installati.
- `$DSH_AGENTS_HOME` è una radice separata, con default `~/.agents`.
- Il launcher Web non accetta `--host 0.0.0.0`; serve un indirizzo locale concreto o un reverse proxy.
- I profili shipped, incluso `web`, si auto-inizializzano al primo avvio; non è richiesto un onboarding interattivo e non servono credenziali per far partire la UI.
- La documentazione di sicurezza consiglia container/VM monouso, privilegi minimi e cautela con plugin e credenziali.
- L'host di sviluppo è Linux x86_64 con Docker e Compose disponibili; le versioni Node/pnpm installate sull'host non sono quelle richieste dal repository, quindi la build deve avvenire nell'immagine.

## Approaches

### A. Immagine multi-stage dalla sorgente — scelta

Dockerfile che clona il repository a un commit completo pinneato, installa le dipendenze, compila i artefatti e produce un runtime con pnpm disponibile. I dati DSH vivono su volumi separati.

Vantaggi: versione controllata, build riproducibile, gestione dei plugin tramite il profilo e persistenza completa.

### B. Immagine basata sul package npm

Installa `@deepseek-ai/dsh` da registry e avvia il comando pubblicato.

Vantaggi: Dockerfile più semplice. Svantaggi: minore controllo sulla versione e restrizioni documentate della CLI npm sulla gestione dei plugin; non è la scelta preferita per questo requisito.

## Design proposto

### File del deliverable

- `Dockerfile`: build multi-stage e runtime.
- `.dockerignore`: esclude dati locali, segreti, volume e artefatti non necessari.
- `entrypoint.sh`: prepara i directory persistenti, verifica che siano scrivibili e avvia DSH.
- `docker-compose.yml`: volumi persistenti, mount della workspace e pubblicazione locale della porta.
- `README.md`: build, avvio, installazione plugin, backup e ripristino.

### Build

- Base Node compatibile con i requisiti del repository.
- pnpm pinned a `11.28.5`.
- Clone del repository e checkout di un commit SHA completo; non seguire un branch mobile in modo implicito.
- `pnpm install --frozen-lockfile` e `pnpm run build`.
- Runtime con gli artefatti buildati e pnpm disponibile per le operazioni sul profilo.

### Persistenza

- `DSH_HOME=/var/lib/dsh`, su volume `dsh-data`.
- `DSH_AGENTS_HOME=/var/lib/dsh-agents`, su volume `dsh-agents`.
- `/workspace` monta `/home/biurea/progetti/containerize-dsh` in scrittura; il percorso host resta configurabile via Compose.
- Default dell'utente container: UID/GID `1000:1000`, configurabile; i volumi devono essere inizializzati con permessi compatibili con l'utente non-root del container.

### Avvio

L'entrypoint avvia il profilo `web` con `--no-open`, `--port 3080` e un indirizzo IPv4 concreto non-loopback del container (mai `0.0.0.0`). Compose pubblica `3080:3080` per consentire l'accesso sia sul host sia da WSL/altra macchina LAN; per l'accesso LAN il browser userà l'indirizzo o hostname host e l'entrypoint riceverà `--trusted-host` con quell'autorità tramite una variabile configurabile (es. `DSH_TRUSTED_HOST`). L'accesso remoto/pubblico resta fuori scope e richiede proxy/TLS esplicito; la pubblicazione LAN va usata solo su reti fidate.

### Plugin

Esempio di flusso previsto:

```sh
docker compose exec dsh pnpm dsh plugin --profile web add <plugin>
docker compose restart dsh
```

Il plugin viene salvato nel profilo persistente; il recreation del container deve conservarlo.

### Verifica

- Build dell'immagine e avvio con Compose.
- Verifica di versione, configurazione e Web UI.
- Installazione di un plugin di test controllato nel profilo.
- Recreation del container e verifica che plugin, patch e configurazione siano ancora presenti.
- Verifica che i file dei progetti host siano accessibili in `/workspace`.

## Decisioni lasciate all'implementazione

- Risolvere e registrare il commit SHA esatto e il tag della base Node durante l'implementazione.
- Scegliere i dettagli tecnici della gestione dei permessi dei volumi, mantenendo il runtime non-root.
- Definire il plugin di test più sicuro e minimo per la verifica.

## Approvazione

Approvato dall'utente il 2026-12-28: build dal source, accesso Web host + LAN, workspace `/home/biurea/progetti/containerize-dsh` montata in `/workspace` in scrittura.
