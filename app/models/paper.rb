class Paper < ApplicationRecord
  belongs_to :user
  has_many :paper_files
  has_many :compile_jobs
  validates :name, presence: { message: "required" }

  def to_h
    attributes.except("created_at", "updated_at")
  end
end
