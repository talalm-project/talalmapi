module Notebooks
  class Retrieve
    def initialize(book, settings)
      @book, @settings = book, settings
    end

    def manual(ids)
      ApiError.invalid(:document_ids) unless ids.is_a?(Array) && ids.present? && ids.all?(String)
      files = @book.notebook_files.where(id: ids).index_by(&:id)
      ids.uniq.map do |id|
        file = files[id] || ApiError.invalid(:document_ids, "invalid")
        [file, Document.new(file.filename, Storage.read(file.object_key)).text]
      end
    end

    def automatic(query, question, k)
      ApiError.invalid(:k, "invalid") unless k.is_a?(Integer) && k.between?(1, 500)
      return [] if @book.notebook_files.empty?

      provider = Embeddings.for(@settings)
      unless @book.readiness(@settings.payload) == "ready"
        raise ApiError.new({ model_settings: ["Notebook files need to finish indexing before automatic retrieval is available."] }, 409)
      end
      @scope = @book.notebook_vectors.where(embedding_config_id: @settings.embedding_config_id)
      return [] unless @scope.exists?
      vector = provider.query(query, question)
      targets = @book.notebook_files.select do |file|
        [file.name, file.filename, File.basename(file.filename, ".*")].any? do |name|
          " #{normalize(question)} ".include?(" #{normalize(name)} ")
        end
      end
      terms = normalize(question).split.uniq
      if targets.empty?
        rows = nearest(@scope, vector, terms, k)
      else
        lists = targets.map { |file| nearest(@scope.where(notebook_file_id: file.id), vector, terms, k) }
        hits = (0...k).flat_map { |i| lists.filter_map { |list| list[i] } }.take(k)
        rows = neighbors(hits)
      end
      files = @book.notebook_files.index_by(&:id)
      rows.map { |row| [files.fetch(row.notebook_file_id), row.text] }
    end

    private

    def neighbors(hits)
      keys = hits.flat_map do |hit|
        [-1, 0, 1].map { |delta| [hit.notebook_file_id, hit.chunk_index + delta] }
      end.uniq
      return [] if keys.empty?

      # Group indices by file to avoid one query per hit. Restore relevance order after loading.
      scopes = keys.group_by(&:first).map do |file_id, pairs|
        @scope.where(notebook_file_id: file_id, chunk_index: pairs.map(&:last))
      end
      rows = scopes.reduce(:or).select(:notebook_file_id, :chunk_index, :text)
        .index_by { |row| [row.notebook_file_id, row.chunk_index] }
      keys.filter_map { |key| rows[key] }
    end

    def nearest(scope, vector, terms, k)
      scope.nearest_neighbors(:embedding, vector, distance: "cosine").limit(k * 3).to_a
        .sort_by { |row| [-(normalize(row.text).split & terms).length, row.neighbor_distance] }.take(k)
    end

    def normalize(value)
      value.downcase.gsub(/[^[:alnum:]]+/, " ").strip
    end
  end
end
