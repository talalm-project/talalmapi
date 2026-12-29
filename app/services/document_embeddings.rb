class DocumentEmbeddings
  MAX_REDUCTIONS = 8

  def initialize(settings)
    @provider = Embeddings.for(settings)
    @size, @overlap = settings.embedding.values_at("chunk_size", "chunk_overlap")
  end

  def call(name, content)
    size, overlap = @size, @overlap
    records = []
    offset = reductions = 0
    while offset < content.length
      window = content[offset, size]
      chunk = window.strip
      if chunk.present?
        begin
          embedding = @provider.vector(chunk)
        rescue Embeddings::InputTooLong
          # Token density varies. Retry this offset and keep the smaller window for this file.
          raise if reductions >= MAX_REDUCTIONS || window.length < 2
          reductions += 1
          size = window.length / 2
          overlap = [overlap, size / 2].min
          next
        end
        index = records.size
        records << { chunk_index: index, text: chunk, embedding: embedding,
          metadata: { source_name: name, chunk_index: index, offset: offset } }
      end
      break if offset + size >= content.length
      offset += size - overlap
    end
    records
  end
end
