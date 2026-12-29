module Notebooks
  class Notes
    def initialize(book)
      @notes = book.notebook_notes
    end

    def create(attrs)
      ApiError.invalid(:data) unless attrs["data"].is_a?(Hash)
      @notes.create!(name: attrs["name"].to_s.strip, data: attrs["data"])
    end

    def toggle(id)
      note = @notes.find(id)
      note.with_lock { note.update!(is_context: note.is_context ? nil : true) }
      note
    end

    def destroy(id)
      @notes.find(id).destroy!
    end
  end
end
