class CreateWorkspace < ActiveRecord::Migration[8.1]
  def change
    enable_extension "vector"
    add_index :users, :email, unique: true
    change_column_default :users, :role, from: "admin", to: "user"

    create_table :embedding_configs, id: :uuid do |t|
      t.string :fingerprint, null: false, index: { unique: true }
      t.integer :dimensions, null: false
      t.jsonb :configuration, null: false
      t.timestamps
    end
    create_table :model_settings, id: false do |t|
      t.integer :id, primary_key: true
      t.check_constraint "id = 1"
      t.integer :revision, default: 0, null: false
      t.jsonb :generation
      t.text :generation_key, :embedding_key
      t.references :embedding_config, type: :uuid, foreign_key: true
      t.references :updated_by, type: :uuid, foreign_key: { to_table: :users }
      t.timestamps
    end
    create_table :notebooks, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :embedding_config, type: :uuid, foreign_key: true
      t.string :title, null: false
      t.text :system_prompt
      t.string :status, default: "active", null: false
      t.jsonb :data, default: {}, null: false
      t.timestamps
    end
    create_table :notebook_files, id: :uuid do |t|
      parent(t, :notebook)
      t.string :filename, :name, :object_key, null: false
      t.string :checksum, :content_type
      t.bigint :byte_size
      t.string :status, default: "pending", null: false, index: true
      t.text :error_message
      t.integer :index_generation, null: false, default: 0
      t.uuid :processing_token
      t.jsonb :data, default: {}, null: false
      t.timestamps
    end
    create_table :notebook_notes, id: :uuid do |t|
      parent(t, :notebook)
      t.string :name, null: false
      t.jsonb :data, default: {}, null: false
      t.boolean :is_context
      t.timestamps
    end
    create_table :notebook_vectors, id: :uuid do |t|
      parent(t, :notebook)
      parent(t, :notebook_file)
      t.references :embedding_config, type: :uuid, foreign_key: true, null: false
      t.integer :chunk_index, null: false
      t.text :text, null: false
      t.vector :embedding, null: false
      t.jsonb :metadata, default: {}, null: false
      t.index [:notebook_file_id, :chunk_index], unique: true
      t.timestamps
    end
    create_table :papers, id: :uuid do |t|
      t.references :user, type: :uuid, foreign_key: true, null: false
      t.string :name, null: false
      t.jsonb :data, default: {}, null: false
      t.timestamps
    end
    create_table :paper_files, id: :uuid do |t|
      parent(t, :paper)
      t.string :path, :filename, :storage_key, null: false
      t.string :content_type
      t.bigint :size
      t.index [:paper_id, :path], unique: true
      t.timestamps
    end
    create_table :compile_jobs, id: :uuid do |t|
      parent(t, :paper)
      t.string :status, :compiler, :builder, :main_file, null: false
      t.string :output_pdf_key, :log_key
      t.text :logs, :error_message
      t.datetime :started_at, :finished_at
      t.timestamps
    end
  end

  private

  def parent(table, name)
    table.references name, type: :uuid, foreign_key: { on_delete: :cascade }, null: false
  end
end
