module Papers
  class Project
    DEFAULTS = { main_file: "main.tex", compiler: "pdflatex", builder: "latexmk", output_dir: "build", phase: "phase_1" }.freeze

    def self.create(user, name)
      Paper.create!(name: name.to_s.strip, user: user, data: DEFAULTS)
    end

    def initialize(paper)
      @paper = paper
      @files = paper.paper_files
    end

    def upload(file, path)
      path = normalize(path.presence || file.name)
      unless path.include?("/")
        root = %w[.gif .jpeg .jpg .pdf .png .svg .webp].include?(File.extname(path).downcase) ? "assets" : "source"
        path = "#{root}/#{path}"
      end
      @paper.with_lock do
        ApiError.invalid(:path, "already taken") if @files.exists?(path: path)
        key = "papers/#{@paper.id}/#{path}"
        Storage.write(key, file.bytes, file.type)
        @files.create!(path: path, filename: file.name, size: file.bytes.bytesize, content_type: file.type, storage_key: key)
      end
    end

    def content(file)
      text = Storage.read(file.storage_key).dup.force_encoding("UTF-8") if file.editable?
      editable = text && text.valid_encoding? && !text.include?("\x00")
      { file: file, editable: !!editable, content: editable ? text : nil,
        message: editable ? nil : "This file type cannot be edited." }
    end

    def update(file, input)
      text = input["content"]
      ApiError.invalid(:file, "not editable") unless file.editable?
      ApiError.invalid(:content) unless text.is_a?(String)
      ApiError.invalid(:content, "too large") if text.bytesize > Upload.limit
      file.with_lock do
        version = input["last_known_updated_at"]
        if version.present? && version != file.updated_at.iso8601(6)
          raise ApiError.new({ message: "This file was changed elsewhere. Please reload before saving." }, 409)
        end
        Storage.write(file.storage_key, text, file.content_type)
        file.update!(size: text.bytesize, updated_at: Time.current)
      end
      { file: file, editable: true, content: text, message: nil }
    end

    def destroy_folder(path)
      folder = normalize(path.to_s.delete_suffix("/"))
      records = @files.where("path LIKE ?", "#{PaperFile.sanitize_sql_like(folder)}/%").to_a
      raise ActiveRecord::RecordNotFound if records.empty?
      remove(records)
      { deleted: true, deleted_count: records.length }
    end

    def remove(files)
      @paper.with_lock do
        files.each do |file|
          Storage.delete(file.storage_key)
          file.destroy!
        end
      end
    end

    def destroy
      @paper.with_lock do
        @files.each { |file| Storage.delete(file.storage_key) }
        @paper.compile_jobs.pluck(:output_pdf_key, :log_key).flatten.compact.uniq.each { |key| Storage.delete(key) }
        @paper.destroy!
      end
    end

    private

    def normalize(value)
      parts = value.to_s.strip.tr("\\", "/").split("/", -1).map { |part| Upload.clean(part) }
      ApiError.invalid(:path, "invalid") if parts.empty? || parts.any?(&:blank?)
      parts.join("/")
    end
  end
end
