module Notebooks
  class Infer
    def initialize(book, input)
      @book, @input = book, input
      @settings = ModelSetting.current
    end

    def execute!
      client = Inference.new(@settings)
      messages = Inference.messages(@input).select { |m| %w[user assistant].include?(m["role"]) }
      question = messages.last
      ApiError.invalid(:prompt) unless question && question["role"] == "user"
      retrieve = Retrieve.new(@book, @settings)
      chunks = if @input["manual_retrieval"] == true
        retrieve.manual(@input["document_ids"])
      else
        query = messages.last(5).pluck("content").join("\n")
        retrieve.automatic(query, question["content"], @input["k"] || 5)
      end
      options = @input.fetch("options", {})
      ApiError.invalid(:options) unless options.is_a?(Hash)
      limits = @settings.generation
      output = options.fetch("max_tokens", limits["default_output_tokens"])
      ApiError.invalid(:options, "Invalid output limit.") unless output.is_a?(Integer) && output.positive?
      # Reserve room for the answer and message delimiters, estimating four characters per token.
      budget = (limits["context_window_tokens"] - output - 64) * 4 - @book.system_prompt.to_s.length - question["content"].length
      ApiError.invalid(:prompt, "Context window exceeded.") unless budget.positive?
      notes = @book.notebook_notes.where(is_context: true).map { |n| "#{n.name}: #{n.context_text}" }
      context = "Notebook notes:\n#{notes.join("\n")}\nNotebook files:\n".first(budget)
      sources = []
      chunks.each do |file, text|
        break if context.length >= budget
        context << "#{file.name} (#{file.filename}): #{text}\n".first(budget - context.length)
        sources << file.source
      end
      history = []
      messages[0...-1].reverse_each do |message|
        budget -= message["content"].length + 16
        break if budget < context.length
        history.unshift(message)
      end
      prompt = { "role" => "user", "content" => "#{context}\nQuestion: #{question['content']}" }
      client.call([*history, prompt], options, system: @book.system_prompt).merge(sources: sources.uniq)
    end
  end
end
