# TalaLM API

The Rails API serves TalaLM. One background worker handles both notebook indexing and LaTeX paper compilation.

## Local Setup

Choose one setup path. Both use the same default API and web ports. The examples assume a checkout of the TalaLM workspace with `talalmapi` and `talalmweb` side by side. Keep local credentials in untracked `.env` files.

### Run natively

Start in `talalmapi/`. Install Ruby 4.1, Bundler 4.1.4, build tools, libpq and libyaml development headers, PostgreSQL 17 with pgvector and pgcrypto, and the RustFS binary. For paper compilation, install `latexmk`, TeX Live with LaTeX Extra, XeTeX, LuaTeX and Latin Modern fonts. The web app uses Node.js 24 and npm.

#### Configure Rails

```sh
bundle install
test -f .env || cp .dotenv.env .env
```

Edit `talalmapi/.env` before preparing the database. Rails and the worker read the same file.

| Variable | Local value or purpose |
| --- | --- |
| `APP_NAME` | Keep `talalmapi_rails_workspace` to use `talalmapi_rails_workspace_development`. |
| `DB_HOST`, `DB_PORT` | Use `localhost` and **change the template port from `55432` to `5432`** for a standard native PostgreSQL server. |
| `DB_USERNAME`, `DB_PASSWORD` | Match your PostgreSQL role and password. The example below uses `developer`. |
| `STORAGE_S3_ENDPOINT` | Use `http://localhost:9000` for local RustFS. |
| `STORAGE_S3_ACCESS_KEY_ID`, `STORAGE_S3_SECRET_ACCESS_KEY` | Match the RustFS access and secret keys. The template uses `rustfsadmin` for both. |
| `STORAGE_S3_BUCKET` | Keep a dedicated development bucket, such as `talalmapi-rails-host-development`. |
| `STORAGE_S3_REGION`, `STORAGE_S3_DOWNLOAD_ENDPOINT` | Optional. The region defaults to `us-east-1`. Set the download URL only if the browser needs a different storage endpoint. |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | Optional initial login. Set these before the first database preparation. |
| `SECRET_KEY_BASE` | Optional in development. Rails generates a local secret. Keep it stable and shared by the API and worker. |

#### Start PostgreSQL and RustFS

Start PostgreSQL using your system's service manager. On Linux with systemd, run the following for a fresh installation. Skip role or database creation if they already exist. Enter the password you chose for `DB_PASSWORD` when prompted.

```sh
sudo systemctl start postgresql
sudo -u postgres createuser --createdb --pwprompt developer
sudo -u postgres createdb --owner=developer talalmapi_rails_workspace_development
sudo -u postgres psql -d talalmapi_rails_workspace_development -v ON_ERROR_STOP=1 \
  -c 'CREATE EXTENSION IF NOT EXISTS vector;' \
  -c 'CREATE EXTENSION IF NOT EXISTS pgcrypto;'
```

In a separate terminal, start RustFS with the template credentials. Keep it running. The [RustFS console](https://docs.rustfs.com/en/administration/console) is available at <http://localhost:9001>.

```sh
mkdir -p "$HOME/.local/share/talalm/rustfs"
RUSTFS_ACCESS_KEY=rustfsadmin RUSTFS_SECRET_KEY=rustfsadmin \
  RUSTFS_ADDRESS=127.0.0.1:9000 RUSTFS_CONSOLE_ADDRESS=127.0.0.1:9001 \
  RUSTFS_CONSOLE_ENABLE=true rustfs "$HOME/.local/share/talalm/rustfs"
```

#### Set up the default admin user

On a fresh development database, the seed creates an active administrator with **admin@example.com** and password **password**. To choose your own login, add `ADMIN_EMAIL` and `ADMIN_PASSWORD` to `talalmapi/.env` first. Then prepare the database, seed the account and create the storage bucket.

```sh
bin/rails db:prepare db:seed services:create_bucket
```

Change the default password in Settings after signing in. Rerunning seeds leaves an existing account with the same email unchanged, including its password and role.

- To create the fixed development login separately, run `bin/rails users:create_default_admin`. It ignores custom admin credentials and skips an existing `admin@example.com` account.
- To add another administrator, set both admin variables to a new email and password in `.env`, then run `bin/rails users:create_admin`. This task rejects an existing email.

#### Run the API, worker and web app

Open three terminals, each starting in `talalmapi/`. Keep each process running.

**API**

```sh
bin/rails server
```

**Indexing and compilation worker**

```sh
bin/jobs
```

**Web app**

```sh
cd ../talalmweb
npm ci
test -f .env || cp .env.dist .env
npm run start
```

The web template sets `API_BASE_URL=http://localhost:3000`, `API_VERSION=v1`, `TOKEN_BEARER` and `CURRENT_USER`. Keep secrets out of these browser settings. If you change the Rails `PORT`, update `API_BASE_URL` and restart the web app.

From another terminal in `talalmapi/`, check that the API returns `{"status":"ok"}` and inspect the workspace diagnostics.

```sh
curl -fsS http://localhost:3000/health
bin/rails system:doctor
```

Sign in at <http://localhost:8000>. Under **Settings → Global models**, enter and test the full inference and embedding URLs, model IDs and any provider keys. Model servers run separately. For local servers, you can instead set `LLM_INFERENCE_ENDPOINT`, `LLM_INFERENCE_MODEL`, `LLM_EMBEDDING_ENDPOINT` and `LLM_EMBEDDING_MODEL` in `.env`, then run `bin/rails system:configure_local_llm`. This fills missing settings and probes the embedding server. Use an existing active admin's `ADMIN_EMAIL`.

### Run with Docker

Install Docker with Compose v2 supporting `include`. Run all commands below from the **TalaLM workspace root**, one level above `talalmapi/`. The root Compose file includes the full development stack. The Compose file inside `talalmapi/` only defines the app and worker.

```sh
test -f .env || cp .env.example .env
```

#### Configure the stack

The defaults work for local development. Edit the **workspace root** `.env` to override them before starting the stack.

| Variables | Development defaults |
| --- | --- |
| `API_PORT`, `API_BASE_URL` | `3000`, `http://localhost:3000`. Update both together. |
| `WEB_PORT`, `API_VERSION` | `8000`, `v1` |
| `TALALM_POSTGRES_PORT` | `55432` on the host. Rails connects to `postgres:5432` internally. |
| `POSTGRES_USER`, `POSTGRES_PASSWORD` | `developer`, `password` on first database initialization |
| `TALALM_STORAGE_PORT`, `TALALM_CONSOLE_PORT` | `9000` for S3 and `9001` for the console. Rails uses `http://rustfs:9000` internally. |
| `RUSTFS_ACCESS_KEY`, `RUSTFS_SECRET_KEY` | Both default to `rustfsadmin`. Compose passes them to Rails and RustFS. |
| `RUSTFS_REGION`, `TALALM_BUCKET` | `us-east-1`, `talalmapi-rails-development` |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | `admin@example.com`, `password` for the initial development seed |

#### Set up the default admin user

For a custom login, set `ADMIN_EMAIL` and uncomment and set `ADMIN_PASSWORD` in the root `.env` before the first start. Otherwise sign in with **admin@example.com** and **password**, then change the password in Settings.

```sh
docker compose up --build -d --wait
docker compose ps -a
curl -fsS http://localhost:3000/health
```

The `api-migrate` container prepares the database, seeds the active admin and creates the bucket automatically. Changing the seed password later leaves existing accounts unchanged.

To add an administrator after startup, set both admin variables in the root `.env` with an unused email and run the following. This uses `api-migrate` because it receives both variables.

```sh
docker compose run --rm api-migrate bin/rails users:create_admin
```

To create the fixed default login separately, run `docker compose exec api bin/rails users:create_default_admin`. It skips an existing account.

#### Check and manage the services

| Service | Purpose and default host address |
| --- | --- |
| `postgres` | PostgreSQL with pgvector on `localhost:55432` |
| `rustfs-perms` | Sets volume permissions before RustFS starts, then exits. |
| `rustfs` | Object storage on <http://localhost:9000> and console on <http://localhost:9001> |
| `api-migrate` | Runs once after PostgreSQL and RustFS are healthy. A successful exit is expected. |
| `api` | Rails API at <http://localhost:3000/health> after initialization |
| `notebook-worker` | Processes indexing and compilation jobs after initialization. |
| `web` | Opens at <http://localhost:8000> after the API is healthy. |

Sign in and open **Settings → Global models**. The default stack does not start model servers. For providers running on the host, try `http://host.docker.internal:8080/v1/chat/completions` and `http://host.docker.internal:8081/v1/embeddings`. Enter the matching model IDs and test both connections. Both Rails containers need access. For Linux servers bound to loopback, see [Use local-llm on Linux](../README.md#use-local-llm-on-linux).

Run these commands independently as needed. Press Ctrl+C to stop following logs.

```sh
docker compose logs -f api notebook-worker
docker compose exec api bin/rails system:doctor
docker compose restart notebook-worker
docker compose down
```

Use `docker compose up --build -d --wait` again after configuration changes. Keep the named volumes when stopping the stack. They hold the database, uploaded files and shared development Rails secret.
