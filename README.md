# talalmapi

Rails API for TalaLM, generated from [Cloudband's Rails starter](https://github.com/cloudband-solutions/default_api_rails/tree/397e0121c1dadf213bc147411f6dd97c80a40a13). The lockfile uses Rails 8.1.4.1 and Ruby 4.1.

## Run locally

The parent workspace Compose stack provides the easiest setup. To run Rails outside Docker, install PostgreSQL client tools, Ruby 4.1, Bundler, latexmk, TeX Live and the desired TeX engines. Start PostgreSQL with pgvector and an S3-compatible service. The example uses the parent development infrastructure and a separate database prefix for host processes.

```sh
cp .dotenv.env .env
bundle install
bundle exec rails db:prepare db:seed services:create_bucket
bundle exec rails server
```

In another terminal run `bin/jobs`. Use `bundle exec rails system:doctor` to check the database and storage configuration. The development seed is admin@example.com with password password unless overridden. Use ADMIN_EMAIL and ADMIN_PASSWORD to seed a production administrator or run `bundle exec rails users:create_admin`. Seeding never overwrites an existing account.

Before running database tasks, verify DB_HOST, DB_PORT, APP_NAME and any DATABASE_URL override. Use an unused Rails database dedicated to this application. The starter derives database names by adding the Rails environment to APP_NAME. Docker uses talalmapi_rails_development, talalmapi_rails_test and talalmapi_rails_production in dedicated PostgreSQL services. Set STORAGE_S3_BUCKET to an exclusive bucket. Maintain a stable SECRET_KEY_BASE across processes and restarts.

## API

Run `bundle exec rails routes` for the full inventory. API_PREFIX defaults to an empty string. POST /login returns a JWT used as a Bearer token. GET /health returns application status. The original notebook, user, dashboard, upload, paper and compilation paths are retained. Local GGUF discovery and per-request model selection are retired.

### Local models with RubyLLM

The API and indexing worker use RubyLLM with separate OpenAI-compatible endpoints. Start both llama.cpp servers using the [Linux workspace setup](../README.md#use-local-llm-on-linux). After seeding the administrator, run the following command from this directory for host Rails.

```sh
bin/rails system:configure_local_llm
```

For the Linux Compose setup, run this from the workspace root instead.

```sh
docker compose -f docker-compose.dev.yml -f docker-compose.local-llm.yml exec api bin/rails system:configure_local_llm
```

The command uses the following defaults. Override them in the host Rails `.env` or pass each override with `exec -e NAME=value` in Compose. Set `ADMIN_EMAIL` if the active administrator differs from `admin@example.com`.

| Variable | Default |
| --- | --- |
| `LLM_INFERENCE_ENDPOINT` | `http://127.0.0.1:8080/v1/chat/completions` |
| `LLM_INFERENCE_MODEL` | `models/Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf` |
| `LLM_EMBEDDING_ENDPOINT` | `http://127.0.0.1:8081/v1/embeddings` |
| `LLM_EMBEDDING_MODEL` | `models/bge-small-f16.gguf` |

Setup fills only missing sections. It probes a new embedding endpoint before saving anything and leaves inference testing to **Settings → Global models**. The database remains authoritative on restart. Use Settings to change saved values, supply optional API keys or confirm a reindex. Give each embedding model a distinct ID. No cloud fallback is configured.

### Global settings

Chunk size and overlap are counted in characters. When the encoder explicitly rejects an oversized input, the worker halves the window at the same offset and caps overlap at half the reduced size. It keeps that size for the rest of the document, with up to eight reductions per document. The saved settings stay unchanged. If chat history exceeds the embedding limit, retrieval retries with the current question alone. An oversized question returns HTTP 422.

GET /system/model_settings returns the revision, configuration flags, model summaries, dimensions and generation limits. Admins also see configuration, key presence and file counts. PUT the current revision with either section or both. Each supplied section is a complete replacement. Omit api_key to retain the saved key for an unchanged URL, send null to clear it or provide a replacement key. Changing a URL with a saved key requires an explicit key decision.

```json
{
  "revision": 0,
  "generation": {
    "endpoint": "http://localhost:8080/v1/chat/completions",
    "model": "chat-model",
    "context_window_tokens": 4096,
    "default_output_tokens": 1024
  },
  "embedding": {
    "endpoint": "http://localhost:8081/v1/embeddings",
    "model": "embedding-model",
    "chunk_size": 1200,
    "chunk_overlap": 120
  }
}
```

Each URL must be a full HTTP or HTTPS endpoint without userinfo, query parameters or fragments. Settings are independent. A generation save validates fields locally. The inference test makes a live call. An embedding save probes the vector length. An HTTP 409 with impact counts requires resubmitting the same revision and change with confirm_reindex set to true. A stale revision requires reloading. Provider failures return sanitized 502 or 504 responses. A missing endpoint returns 503.

Admins can POST a prompt to /system/model_settings/infer or /system/model_settings/embed. POST a multipart file to /system/model_settings/generate_embeddings to inspect chunks. Notebook files support TXT, PDF, DOCX, PPTX and XLSX up to 5 MiB. Automatic retrieval uses pgvector cosine distance and lexical reranking. Manual retrieval reads selected documents directly. Context budgets estimate four characters per token.

### Background work and recovery

The worker uses PostgreSQL session advisory locks. It retries abandoned processing claims when a worker exits. A reindex invalidates the previous processing token. Compile requests return pending jobs. Poll /papers/{id}/compile-jobs/{job_id} for success or failure. A successful compile updates /papers/{id}/latest-pdf.

Run `bundle exec rails system:create_backup` with pg_dump installed and BACKUP_DIR pointing to private persistent storage. Pause writes beforehand. Each directory contains a custom-format database dump, object contents and objects.json mapping stored names to bucket keys. Keep the encryption secret separately. To recover, restore the dump into an empty database with pg_restore, upload each mapped file to its original key in an empty bucket, and restore the original secret.

The destructive `system:restore_factory_settings` task requires CONFIRM_RESET equal to the exact database name followed by a slash and bucket name. It clears the dedicated workspace and reruns seeds. Never point it at shared storage.

## Tests

```sh
RAILS_ENV=test bundle exec rails db:prepare
bundle exec rspec
bundle exec rails zeitwerk:check
```

The suite uses a real PostgreSQL database with pgvector and a real latexmk installation. WebMock isolates provider HTTP calls. See [SCHEMA.md](SCHEMA.md) for persistence details.
