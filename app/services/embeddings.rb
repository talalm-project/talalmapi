class Embeddings < Provider
  class InputTooLong < ApiError; end

  def self.for(settings)
    new(settings.embedding, settings.embedding_key, settings.embedding_config&.dimensions)
  end

  def initialize(config, key, dimensions = nil)
    super(config, key)
    @dimensions = dimensions
  end

  def query(text, question)
    vector(text)
  rescue InputTooLong
    raise if text == question
    vector(question)
  end

  def vector(text)
    ApiError.invalid(:input) unless text.is_a?(String) && text.present?
    rows = post(input: text)["data"]
    invalid_response! unless rows.is_a?(Array) && rows.first.is_a?(Hash)
    vector = rows.first["embedding"]
    invalid_response! unless vector.is_a?(Array) && vector.size.between?(1, 16_000) &&
      vector.all? { |v| v.is_a?(Numeric) && v.finite? } && vector.any?(&:nonzero?) &&
      (!@dimensions || vector.size == @dimensions)
    vector
  end

  private

  def provider_error!(response)
    if response.status == 413 || (response.status == 400 &&
        response.body.to_s.match?(/input .*too large to process|maximum context length|context_length_exceeded/i))
      raise InputTooLong.new({ message: "Embedding input too long. Shorten the question or reduce the chunk size." }, 422)
    end
    super
  end
end
