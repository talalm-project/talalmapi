module Notebooks
  class Files
    def initialize(book)
      @book = book
    end

    def create(name, input)
      ApiError.invalid(:name) if name.blank?
      file = Upload.new(input, limit: 5.megabytes)
      ApiError.invalid(:file, "unsupported file type") unless Document::EXTENSIONS.include?(File.extname(file.name).downcase)
      key = "notebooks/#{@book.id}/#{SecureRandom.uuid}/#{file.name}"
      Storage.write(key, file.bytes, file.type)
      @book.with_lock do
        @book.notebook_files.create!(name: name.strip, filename: file.name, content_type: file.type,
          object_key: key, checksum: Digest::SHA256.hexdigest(file.bytes), byte_size: file.bytes.bytesize,
          data: { url: Storage.url(key) })
      end
    end

    def reindex
      settings = ModelSetting.current
      settings.with_lock do
        ApiError.invalid(:embedding, "Configure embeddings first.") unless settings.embedding
        @book.update!(embedding_config_id: settings.embedding_config_id)
        count = NotebookFile.requeue(@book.notebook_files)
        { message: "ok", files: count, deleted_vectors: 0 }
      end
    end

    def destroy(file = nil)
      @book.with_lock do
        if file && !%w[pending active failed].include?(file.lock!.status)
          ApiError.invalid(:status, "cannot delete")
        end
        (file ? [file] : @book.notebook_files).each { |f| Storage.delete(f.object_key) }
        (file || @book).destroy!
      end
    end
  end
end
