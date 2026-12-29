class NotebookNote < ApplicationRecord
  belongs_to :notebook
  validates :name, presence: { message: "required" }

  def context_text
    return data["content"] if data["content"].is_a?(String)
    if data["blocks"].is_a?(Array)
      text = data["blocks"].grep(Hash).filter_map { |block| block["text"] }.join("\n")
      return text if text.present?
    end
    data["response"].is_a?(String) ? data["response"] : data.to_json
  end

  def to_h
    attributes.except("created_at", "updated_at")
  end
end
