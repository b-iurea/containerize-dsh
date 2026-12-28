# CLI semplificata `ddsh` per DSH in Docker

Data: 2026-12-28
Stato: approvato

## Intent

Ridurre i comandi Docker Compose e DSH lunghi in una CLI shell semplice, senza modificare l'applicazione DSH o il funzionamento dei volumi persistenti.

## Goals

- Fornire un unico eseguibile POSIX `ddsh` nella root del progetto.
- Semplificare plugin, avvio, stato, log, shell e visualizzazione delle credenziali di avvio.
- Mantenere i plugin nel profilo `web` e nei volumi `dsh-data`/`dsh-agents`.

## Non-goals

- Non riscrivere DSH o il Dockerfile per la CLI.
- Non salvare token, cookie o altre credenziali nel repository o nello script.
- Non sostituire Docker Compose con una gestione diversa dei container.

## Approaches

### A. Script POSIX `ddsh` — scelta

Un unico script che risolve la directory del progetto e invoca `docker compose` e `dsh plugin`. È il modo più semplice e coerente con la richiesta; un symlink opzionale in `~/.local/bin` consente `ddsh` globale.

### B. Script con file di configurazione

Come A, ma con un file separato per directory Compose, UID/GID e altri parametri. Più flessibile, ma non necessario per il perimetro richiesto.

### C. CLI Go o Python

Più robusta per parsing e test, ma introduce una dipendenza e non rispetta la richiesta di un semplice `.sh`.

## Design proposto

### Comandi iniziali

- `ddsh add plugin <package|path>`: installa nel profilo `web` e riavvia il servizio.
- `ddsh remove plugin <package>`: rimuove dal profilo `web` e riavvia il servizio.
- `ddsh list plugins`: elenca le dipendenze del profilo persistente.
- `ddsh view token`: stampa il token di avvio solo su richiesta esplicita.
- `ddsh view url`: stampa l'URL di login completo.
- `ddsh up`, `ddsh down`, `ddsh restart`, `ddsh build`: wrapper Compose.
- `ddsh status`, `ddsh logs` (token redactti), `ddsh shell`: stato, log e shell del container.

### Token e URL

Il token di avvio DSH è generato nel processo e stampato nell'URL di startup. `view token`/`view url` leggono l'ultima entry di startup dai log del container corrente; non possono recuperare un token dopo la rotazione dei log o la recreazione del container. In quel caso la CLI deve segnalare il problema e suggerire un restart, senza stampare token vecchi come se fossero validi.

La CLI non scrive il token in file e non lo include nei propri log; `ddsh logs` lo sostituisce con `<redacted>`. Il token resta una credenziale: i comandi espliciti `view token`/`view url` vanno usati solo sul proprio container.

### Permessi e persistenza

- Eseguire i comandi nel container come UID/GID configurati, default `1000:1000`.
- Non usare `docker compose down -v` nei wrapper.
- I plugin restano nei volumi anche dopo `restart`, `down` e `up`.

## Vincoli

- Script POSIX per target Linux x86_64; sono ammessi gli utility standard già usati (`dirname`, `readlink`, `awk`, `sed`, e opzionale `realpath`), senza pacchetti aggiuntivi oltre a `sh` e Docker Compose. Senza `realpath`, sono canonicalizzabili solo le directory esistenti e gli altri path sono rifiutati.
- Nessun segreto nel repository o nell'immagine.
- Runtime DSH non-root e workspace montata in `/workspace`.

## Verifica prevista

- `sh -n ddsh` e controllo dell'help.
- Test dei wrapper Compose contro il container esistente.
- Installazione, elenco e rimozione del fixture locale.
- Verifica che `view token` non stampi token obsoleti e che la persistenza dei plugin rimanga intatta.

## Decisioni approvate

- Perimetro dei comandi iniziali approvato.
- `add plugin` e `remove plugin` riavviano automaticamente il servizio.
