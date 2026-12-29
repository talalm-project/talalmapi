class Upload
  attr_reader :name, :bytes, :type

  def self.limit
    ENV.fetch("STORAGE_MAX_CONTENT_LENGTH_MB", "100").to_i.megabytes
  end

  def self.clean(name)
    ActiveSupport::Inflector.transliterate(name.to_s).strip.gsub(/\s+/, "_").gsub(/[^a-zA-Z0-9_.-]/, "").sub(/\A[._]+/, "")
  end

  def initialize(file, filename: nil, limit: Upload.limit)
    ApiError.invalid(:file) unless file.respond_to?(:original_filename)
    ApiError.invalid(:file, "too large") if file.size > limit
    @name = Upload.clean(filename.presence || file.original_filename).presence || "file"
    @type = file.content_type.presence || "application/octet-stream"
    @bytes = file.read.to_s.b
  end

  def store!
    key = "uploads/#{SecureRandom.uuid}/#{name}"
    Storage.write(key, bytes, type)
    { key: key, filename: name, content_type: type, byte_size: bytes.bytesize, url: Storage.url(key) }
  end
end
