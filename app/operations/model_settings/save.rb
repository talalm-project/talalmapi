module ModelSettings
  class Save
    DEFAULTS = {
      "generation" => { "context_window_tokens" => 4096, "default_output_tokens" => 1024 },
      "embedding" => { "chunk_size" => 1200, "chunk_overlap" => 120 }
    }.freeze

    def initialize(user, input)
      @user, @input = user, input
      @row = ModelSetting.current
    end

    def execute!
      check_revision!
      ApiError.invalid(:configuration) unless @input.keys.intersect?(DEFAULTS.keys)
      generation, generation_key = section("generation")
      embedding, embedding_key = section("embedding")
      # Probe outside the lock. Recheck the revision before committing the result.
      dimensions = Embeddings.new(embedding, embedding_key).vector("dimension check").length if @input.key?("embedding")
      @row.with_lock do
        check_revision!
        @row.assign_attributes(generation: generation, generation_key: generation_key, embedding_key: embedding_key)
        set_embedding(embedding, dimensions) if dimensions
        @row.update!(revision: @row.revision + 1, updated_by_id: @user.id)
      end
      @row.payload(admin: true)
    end

    private

    def check_revision!
      raise ApiError.new({ message: "Settings changed. Reload before saving." }, 409) unless @input["revision"] == @row.revision
    end

    def section(name)
      old = @row.public_send(name)
      key = @row.public_send("#{name}_key")
      return [old, key] unless @input.key?(name)
      raw = @input[name]
      ApiError.invalid(name, "Invalid configuration.") unless raw.is_a?(Hash)
      defaults = DEFAULTS.fetch(name)
      config = defaults.merge(raw.slice("endpoint", "model", *defaults.keys))
      url = URI.parse(config["endpoint"].to_s)
      unless url.is_a?(URI::HTTP) && url.host.present? && !url.userinfo && !url.fragment && !url.query
        ApiError.invalid(name, "Use a complete HTTP(S) endpoint without credentials, query or fragment.")
      end
      if key && old&.dig("endpoint") != config["endpoint"] && !raw.key?("api_key")
        ApiError.invalid(name, "Replace or clear the API key when changing the endpoint.")
      end
      key = raw["api_key"].presence if raw.key?("api_key")
      ApiError.invalid(name, "Invalid API key.") if key && (!key.is_a?(String) || key.match?(/[[:cntrl:]]/))
      ApiError.invalid(name, "Model is required.") unless config["model"].is_a?(String) && config["model"].present?
      limit, offset = config.values_at(*defaults.keys)
      minimum, floor = name == "generation" ? [512, 1] : [1, 0]
      unless limit.is_a?(Integer) && offset.is_a?(Integer) && limit >= minimum && offset.between?(floor, limit - 1)
        ApiError.invalid(name, "Invalid token or chunk limits.")
      end
      [config, key]
    rescue URI::InvalidURIError
      ApiError.invalid(name, "Invalid endpoint URL.")
    end

    def set_embedding(config, dimensions)
      fingerprint = Digest::SHA256.hexdigest([config.sort, dimensions].to_json)
      return if @row.embedding_config&.fingerprint == fingerprint
      books = Notebook.lock.to_a
      files = NotebookFile.where(notebook_id: books.map(&:id))
      if files.exists? && @input["confirm_reindex"] != true
        raise ApiError.new({ message: "Changing embeddings requires rebuilding notebook files.",
          impact: { notebooks: books.length, files: files.count } }, 409)
      end
      @row.embedding_config = EmbeddingConfig.find_or_create_by!(fingerprint: fingerprint) do |record|
        record.assign_attributes(configuration: config, dimensions: dimensions)
      end
      Notebook.where(id: books.map(&:id)).update_all(embedding_config_id: @row.embedding_config_id)
      NotebookFile.requeue(files)
    end
  end
end
