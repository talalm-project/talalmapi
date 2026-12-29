class ModelSetting < ApplicationRecord
  belongs_to :embedding_config, optional: true
  encrypts :generation_key, :embedding_key

  def self.current
    find_or_create_by!(id: 1)
  end

  def embedding
    embedding_config&.configuration
  end

  def payload(admin: false)
    result = {
      configured: generation.present? && embedding.present?, revision: revision, can_edit: admin,
      generation_configured: generation.present?, embedding_configured: embedding.present?,
      embedding_config_id: embedding_config_id,
      generation: generation && { name: generation["model"], limits: generation.slice("context_window_tokens", "default_output_tokens") },
      embedding: embedding && { name: embedding["model"], dimensions: embedding_config.dimensions }
    }
    if admin
      result[:configuration] = {
        generation: generation&.merge(api_key_set: generation_key.present?),
        embedding: embedding&.merge(api_key_set: embedding_key.present?)
      }
      result[:files] = NotebookFile.group(:status).count
    end
    result
  end
end
