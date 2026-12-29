module Papers
  class Assistant
    SYSTEM = "Create only a LaTeX snippet for the user using the supplied references. Return exactly one fenced latex code block without explanation."

    def initialize(paper, input)
      @paper, @input = paper, input
    end

    def execute!
      prompt = @input["user_prompt"]
      validate_input!(prompt)
      documents = selected(@paper.paper_files, "document_ids")
      notes = selected(@paper.data.fetch("notes", []), "note_ids")
      book = Notebook.find_by(id: @input["notebook_id"], user_id: @paper.user_id) if @input["notebook_id"]
      if @input["notebook_id"] && !book
        @errors["notebook_id"] = ["not found"]
      elsif !book && (@input["notebook_note_ids"].present? || @input["notebook_file_ids"].present?)
        @errors["notebook_id"] = ["required"]
      end
      book_notes = selected(book&.notebook_notes || [], "notebook_note_ids")
      book_files = selected(book&.notebook_files || [], "notebook_file_ids")
      raise ApiError.new(@errors) if @errors.any?

      references = documents.map do |file|
        file.editable? ? "#{file.path}: #{Storage.read(file.storage_key).force_encoding('UTF-8').scrub}" : file.path
      end
      references.concat(notes)
      book_notes.each { |note| references << { name: note.name, content: note.context_text } }
      book_files.each do |file|
        references << "#{file.name}: #{Document.new(file.filename, Storage.read(file.object_key)).text}"
      end
      settings = ModelSetting.current
      client = Inference.new(settings)
      limits = settings.generation
      budget = (limits["context_window_tokens"] - limits["default_output_tokens"]) * 4 - prompt.length - SYSTEM.length - 64
      ApiError.invalid(:user_prompt, "Context window exceeded.") unless budget.positive?
      message = "#{prompt}\nReferences:\n#{references.to_json.first(budget)}"
      result = client.call([{ role: "user", content: message }], { "temperature" => 0 }, system: SYSTEM)
      answer = result.dig(:response, "choices", 0, "message", "content").strip
      content = answer[/`{3}(?:latex|tex)?\s*(.*?)`{3}/mi, 1]&.strip || answer
      { message: "```latex\n#{content}\n```", content: content }
    end

    private

    def validate_input!(prompt)
      @errors = {}
      @errors["user_prompt"] = ["required"] unless prompt.is_a?(String) && prompt.present?
      %w[document_ids note_ids notebook_file_ids notebook_note_ids].each do |key|
        ids = @input[key] || []
        @errors[key] = ["invalid"] unless ids.is_a?(Array) && ids.all? { |id| id.is_a?(String) && id.present? }
      end
      id = @input["notebook_id"]
      @errors["notebook_id"] = ["invalid"] unless id.nil? || (id.is_a?(String) && id.present?)
      raise ApiError.new(@errors) if @errors.any?
    end

    def selected(records, key)
      ids = @input[key]
      return [] if ids.blank?
      by_id = records.index_by { |record| record["id"] }
      @errors[key] = ["invalid"] unless (ids - by_id.keys).empty?
      by_id.values_at(*ids.uniq)
    end
  end
end
