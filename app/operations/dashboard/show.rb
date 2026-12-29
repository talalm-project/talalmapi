module Dashboard
  class Show
    def initialize(user)
      @user = user
    end

    def execute!
      settings = ModelSetting.current.payload
      books = Notebook.where(user: @user).includes(:notebook_files).order(created_at: :desc)
      rows = books.map do |book|
        counts = summary(book.notebook_files)
        { notebook: book.to_h(settings), health: health(book, counts), file_summary: counts }
      end
      by_id = rows.to_h { |row| [row[:notebook]["id"], row[:notebook]] }
      files = books.flat_map(&:notebook_files)
      counts = summary(files)
      attention = files.reject { |f| f.status == "active" }.sort_by { |f| [f.status == "failed" ? 0 : 1, -f.created_at.to_f] }
      empty = books.count { |book| book.notebook_files.empty? }
      { notebooks: rows, model_settings: settings,
        attention_files: attention.first(8).map { |file| file.to_h.merge(notebook: by_id[file.notebook_id]) },
        summary: { notebooks_count: books.size, active_notebooks_count: rows.count { |r| r[:health] == "active" },
          active_files_count: counts[:active], queued_files_count: counts[:queued], failed_files_count: counts[:failed],
          notebooks_without_files_count: empty, total_file_bytes: files.sum { |f| f.byte_size.to_i },
          needs_attention_count: attention.size + empty } }
    end

    private

    def summary(files)
      counts = files.map(&:status).tally
      { active: counts.fetch("active", 0), failed: counts.fetch("failed", 0), total: files.size,
        queued: counts.values_at("pending", "uploading", "processing").compact.sum }
    end

    def health(book, counts)
      return "failed" if book.status == "failed" || counts[:failed].positive?
      return "processing" if book.status == "processing" || counts[:queued].positive?
      counts[:total].zero? ? "pending" : book.status
    end
  end
end
