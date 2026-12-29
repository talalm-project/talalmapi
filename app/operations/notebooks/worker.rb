module Notebooks
  class Worker
    def run_once
      settings = ModelSetting.current
      return false unless settings.embedding
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        # Hold a session lock over the remote calls without holding a transaction.
        # A dead worker releases the lock, making its processing file eligible again.
        candidates = NotebookFile.where(status: %w[pending processing]).order(:created_at)
        candidates.pluck(:id).each do |id|
          lock = Digest::SHA256.digest(id).unpack1("q>")
          next unless connection.select_value("SELECT pg_try_advisory_lock(#{lock})")
          begin
            file = claim(id, settings)
            next unless file
            process(file, settings)
            return true
          ensure
            connection.execute("SELECT pg_advisory_unlock(#{lock})")
          end
        end
      end
      false
    end

    private

    def claim(id, settings)
      NotebookFile.transaction do
        file = NotebookFile.lock.find_by(id: id, status: %w[pending processing])
        next unless file && file.notebook.embedding_config_id == settings.embedding_config_id
        file.update!(processing_token: SecureRandom.uuid, status: "processing", error_message: nil)
        file
      end
    end

    def process(file, settings)
      scope = NotebookFile.where(id: file.id, processing_token: file.processing_token,
        index_generation: file.index_generation, status: "processing")
      records = Document.new(file.filename, Storage.read(file.object_key)).records(settings)
      NotebookFile.transaction do
        current = scope.lock.first
        next unless current && current.notebook.embedding_config_id == settings.embedding_config_id
        current.notebook_vectors.delete_all(:delete_all)
        records.each do |attributes|
          current.notebook_vectors.create!(attributes.merge(notebook_id: current.notebook_id,
            embedding_config_id: settings.embedding_config_id))
        end
        current.update!(status: "active", processing_token: nil)
      end
    rescue StandardError => error
      Rails.logger.error("Indexing #{file.id} failed: #{error.class}")
      message = error.is_a?(ApiError) ? error.payload.values.flatten.join(" ") : "Document processing failed."
      scope.update_all(status: "failed", processing_token: nil, error_message: message)
    end
  end
end
