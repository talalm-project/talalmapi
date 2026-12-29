# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_29_000001) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pgcrypto"
  enable_extension "vector"

  create_table "compile_jobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "paper_id", null: false
    t.string "status", null: false
    t.string "compiler", null: false
    t.string "builder", null: false
    t.string "main_file", null: false
    t.string "output_pdf_key"
    t.string "log_key"
    t.text "logs"
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["paper_id"], name: "index_compile_jobs_on_paper_id"
  end

  create_table "embedding_configs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "fingerprint", null: false
    t.integer "dimensions", null: false
    t.jsonb "configuration", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fingerprint"], name: "index_embedding_configs_on_fingerprint", unique: true
  end

  create_table "model_settings", id: :serial, force: :cascade do |t|
    t.integer "revision", default: 0, null: false
    t.jsonb "generation"
    t.text "generation_key"
    t.text "embedding_key"
    t.uuid "embedding_config_id"
    t.uuid "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding_config_id"], name: "index_model_settings_on_embedding_config_id"
    t.index ["updated_by_id"], name: "index_model_settings_on_updated_by_id"
    t.check_constraint "id = 1"
  end

  create_table "notebook_files", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "notebook_id", null: false
    t.string "filename", null: false
    t.string "name", null: false
    t.string "object_key", null: false
    t.string "checksum"
    t.string "content_type"
    t.bigint "byte_size"
    t.string "status", default: "pending", null: false
    t.text "error_message"
    t.integer "index_generation", default: 0, null: false
    t.uuid "processing_token"
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["notebook_id"], name: "index_notebook_files_on_notebook_id"
    t.index ["status"], name: "index_notebook_files_on_status"
  end

  create_table "notebook_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "notebook_id", null: false
    t.string "name", null: false
    t.jsonb "data", default: {}, null: false
    t.boolean "is_context"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["notebook_id"], name: "index_notebook_notes_on_notebook_id"
  end

  create_table "notebook_vectors", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "notebook_id", null: false
    t.uuid "notebook_file_id", null: false
    t.uuid "embedding_config_id", null: false
    t.integer "chunk_index", null: false
    t.text "text", null: false
    t.vector "embedding", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding_config_id"], name: "index_notebook_vectors_on_embedding_config_id"
    t.index ["notebook_file_id", "chunk_index"], name: "index_notebook_vectors_on_notebook_file_id_and_chunk_index", unique: true
    t.index ["notebook_file_id"], name: "index_notebook_vectors_on_notebook_file_id"
    t.index ["notebook_id"], name: "index_notebook_vectors_on_notebook_id"
  end

  create_table "notebooks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "embedding_config_id"
    t.string "title", null: false
    t.text "system_prompt"
    t.string "status", default: "active", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding_config_id"], name: "index_notebooks_on_embedding_config_id"
    t.index ["user_id"], name: "index_notebooks_on_user_id"
  end

  create_table "paper_files", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "paper_id", null: false
    t.string "path", null: false
    t.string "filename", null: false
    t.string "storage_key", null: false
    t.string "content_type"
    t.bigint "size"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["paper_id", "path"], name: "index_paper_files_on_paper_id_and_path", unique: true
    t.index ["paper_id"], name: "index_paper_files_on_paper_id"
  end

  create_table "papers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_papers_on_user_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "encrypted_password", null: false
    t.string "first_name", null: false
    t.string "last_name", null: false
    t.string "role", default: "user", null: false
    t.string "status", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "compile_jobs", "papers", on_delete: :cascade
  add_foreign_key "model_settings", "embedding_configs"
  add_foreign_key "model_settings", "users", column: "updated_by_id"
  add_foreign_key "notebook_files", "notebooks", on_delete: :cascade
  add_foreign_key "notebook_notes", "notebooks", on_delete: :cascade
  add_foreign_key "notebook_vectors", "embedding_configs"
  add_foreign_key "notebook_vectors", "notebook_files", on_delete: :cascade
  add_foreign_key "notebook_vectors", "notebooks", on_delete: :cascade
  add_foreign_key "notebooks", "embedding_configs"
  add_foreign_key "notebooks", "users"
  add_foreign_key "paper_files", "papers", on_delete: :cascade
  add_foreign_key "papers", "users"
end
