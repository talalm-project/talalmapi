# Workspace schema

PostgreSQL with pgcrypto and vector. Domain IDs are UUIDs. All tables include created_at and updated_at. The generated db/schema.rb records exact constraints and indexes.

| Table | Purpose and relationships |
| --- | --- |
| users | Unique email, bcrypt password hash, first and last names, role, status and soft deletion. |
| model_settings | Singleton integer ID 1. Revision, generation JSON, encrypted generation and embedding keys, current embedding config and updating user. |
| embedding_configs | Secret-free endpoint, model and chunking JSON, detected dimensions and unique fingerprint. |
| notebooks | Owner, title, system prompt, status, JSON data and embedding configuration. |
| notebook_files | Notebook, display and file names, storage key, checksum, MIME type, size, data, status, error, processing token and index generation. |
| notebook_notes | Notebook, name, JSON content and nullable context flag. |
| notebook_vectors | Notebook, file, embedding configuration, chunk index, text, metadata and variable-dimension pgvector value. Each file and chunk index pair is unique. |
| papers | Owner, name and project configuration including the latest successful compile. |
| paper_files | Paper, relative path, filename, content type, size and storage key. Paths are unique per paper. |
| compile_jobs | Paper, compiler, builder, main file, status, output keys, logs, errors and start and finish times. |

Notebook and paper child records cascade on deletion. Embedding changes requeue files and increment their index generation. An indexing transaction replaces the complete vector set only if the worker still owns the claim. Retrieval filters by embedding configuration and waits for active files.
