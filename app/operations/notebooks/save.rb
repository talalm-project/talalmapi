module Notebooks
  class Save
    def initialize(user, attrs, book = nil)
      @user, @attrs, @book = user, attrs, book
    end

    def execute!
      title = @attrs["title"].to_s.strip
      if @book
        @book.update!(title: title)
        return @book
      end
      settings = ModelSetting.current
      settings.with_lock do
        prompt = @attrs["system_prompt"].to_s.strip.presence || Rails.root.join("config/prompts/notebook.txt").read.strip
        Notebook.create!(title: title, system_prompt: prompt, user: @user, embedding_config_id: settings.embedding_config_id)
      end
    end
  end
end
