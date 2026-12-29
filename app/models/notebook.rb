class Notebook < ApplicationRecord
  belongs_to :user
  has_many :notebook_files
  has_many :notebook_notes
  has_many :notebook_vectors
  validates :title, presence: { message: "required" }

  def readiness(settings)
    return "unconfigured" unless settings[:embedding_config_id]
    return "pending" if embedding_config_id != settings[:embedding_config_id]
    return "failed" if notebook_files.any? { |file| file.status == "failed" }
    notebook_files.all? { |file| file.status == "active" } ? "ready" : "pending"
  end

  def to_h(settings = ModelSetting.current.payload)
    attributes.except("created_at", "updated_at").merge(files_count: notebook_files.size,
      model_settings: settings, embedding_readiness: readiness(settings))
  end
end
