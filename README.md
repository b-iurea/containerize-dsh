# DeepSeek Harness in Docker

Immagine multi-stage costruita dalla sorgente di `deepseek-ai/deepseek-harness`, con commit pinneato `a27af8b2726eccfcbdbffc1c79b5100248bb81bc`, Node `24.22.3` e pnpm `11.28.5`.

## Requisiti

- Docker Engine e Docker Compose v2 su Linux x86_64.
- Docker daemon e rete per la prima build (clone GitHub e download delle dipendenze).
- La workspace host deve essere scrivibile dall'UID/GID del container; il default `1000:1000` corrisponde al proprietario della workspace fornita.

## Avvio

```sh
cd /home/biurea/progetti/containerize-dsh
# Se .env non esiste, crea una copia dell'esempio:
cp .env.example .env
# Modifica .env se necessario, poi:
docker compose build
docker compose up -d
./ddsh logs
```

Il profilo Web si inizializza automaticamente al primo avvio. Il launcher stampa un URL con un token di avvio usa-e-getta: aprilo nel browser per creare la sessione. Una richiesta senza token restituisce `401`, è il comportamento di autenticazione atteso, non un errore di avvio.

### Accesso locale

Con `.env.example` il URL pubblicizzato è `http://127.0.0.1:3081`. Se modifichi `DSH_HOST_PORT`, aggiorna anche la porta in `DSH_PUBLIC_URL`.

### Accesso LAN

Su una rete fidata, imposta l'indirizzo che il browser userà:

Trova l'IP con `hostname -I | awk '{print $1}'`, poi scrivi l'IP reale in `.env` (non lasciare variabili shell letterali):

```dotenv
DSH_PUBLIC_URL=http://192.168.1.50:3081
DSH_TRUSTED_HOST=192.168.1.50
```

Sostituisci `192.168.1.50` con il tuo IP o hostname e poi:

```sh
docker compose up -d --force-recreate
```

`DSH_PUBLIC_URL` pubblicizza l'URL; `DSH_TRUSTED_HOST` autorizza l'autorità `Host` del browser. Sono due impostazioni distinte. L'entrypoint passa `--trusted-host` solo quando la variabile è valorizzata. Non esporre la porta su Internet: per pubblicazione pubblica servono proxy, TLS e una configurazione esplicita.

Il file `.env` fornito in questa workspace è già configurato per l'indirizzo LAN corrente; aggiornalo se l'IP cambia.

## Plugin persistenti

I plugin vengono installati nel profilo `web`, non nell'immagine. Esempio con il bundle locale di test:

```sh
docker compose exec --user 1000:1000 dsh \
  pnpm --config.verify-deps-before-run=false \
  dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle
docker compose restart dsh
```

Per un plugin reale usa il suo nome npm o il percorso del package. Il profilo persistente contiene `package.json`, lockfile, patch e `node_modules`; questi dati restano nei volumi anche dopo `docker compose down` e `up`.

## CLI `ddsh`

Lo script `ddsh` semplifica i comandi Docker Compose e DSH ed è eseguibile dalla root del progetto (o tramite un symlink in `~/.local/bin`):

```sh
./ddsh up
./ddsh status
./ddsh logs
./ddsh shell
./ddsh restart
./ddsh down
./ddsh build

./ddsh add plugin @scope/plugin
./ddsh add plugin ./tests/fixtures/dsh-bundle
./ddsh remove plugin @scope/plugin
./ddsh list plugins
```

`add plugin` e `remove plugin` riavviano automaticamente il servizio. I percorsi relativi sono risolti dalla directory da cui lanci `ddsh`; i percorsi dentro `WORKSPACE_PATH` vengono convertiti in `/workspace/...`, mentre i percorsi esterni vengono rifiutati. `ddsh logs` nasconde i token nei log; `down` non elimina i named volume.

Per recuperare le credenziali di avvio solo quando serve:

```sh
./ddsh view token
./ddsh view url
```

Questi comandi leggono l'ultima entry di startup del container corrente. Il token cambia a ogni restart e non può essere recuperato dopo la rotazione dei log o la recreazione del container: in quel caso la CLI segnala l'errore e suggerisce `ddsh restart`. Non salvare token o URL in file di versione.

## Workspace e permessi

Compose monta la workspace host in `/workspace` in scrittura:

```yaml
- ${WORKSPACE_PATH:-/home/biurea/progetti/containerize-dsh}:/workspace
```

Il processo DSH gira con `gosu` come UID/GID configurato, non come root. Se cambi `DSH_UID`/`DSH_GID`, assicurati che la workspace host sia scrivibile da quel proprietario; l'entrypoint cambia la proprietà dei volumi DSH, non quella dei file host montati.

## Persistenza e backup

- `dsh-data`: `$DSH_HOME` (`/var/lib/dsh`), inclusi profili, plugin, credenziali locali e sessioni.
- `dsh-agents`: `$DSH_AGENTS_HOME` (`/var/lib/dsh-agents`), skills e configurazione agent.

`docker compose down` conserva i named volume. `docker compose down -v` li elimina: non usarlo se vuoi conservare configurazione e plugin. Per il backup, esporta i due volume con `docker volume inspect` e una copia tar del loro contenuto; proteggi il backup perché contiene credenziali.

## Verifiche

```sh
sh -n ddsh
sh tests/test_container_config.sh
sh tests/test_ddsh_cli.sh
docker compose config --quiet
```

Per il test di persistenza, installa il fixture come sopra, ricreando il container con `docker compose up -d --force-recreate` e controllando che `@dsh-containerize/fixture` sia ancora in `/var/lib/dsh/profiles/web/package.json`.

## Sicurezza

Nessuna API key, token o credenziale viene copiato nell'immagine. `.env` è escluso dal build context. I named volume contengono dati sensibili: limitane l'accesso e non pubblicare la porta su reti non fidate.
