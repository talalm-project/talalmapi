class NotebookFile < ApplicationRecord
  belongs_to :notebook
  has_many :notebook_vectors
  validates :name, presence: true

  def self.requeue(files)
    files.update_all(status: "pending", error_message: nil, processing_token: nil,
      index_generation: Arel.sql("index_generation + 1"), updated_at: Time.current)
  end

  def to_h
    attributes.except("created_at", "updated_at", "index_generation", "processing_token")
  end

  def source
    attributes.slice("id", "name", "filename", "content_type", "byte_size").merge("url" => data["url"])
  end
end
