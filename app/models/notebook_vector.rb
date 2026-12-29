class NotebookVector < ApplicationRecord
  belongs_to :notebook
  belongs_to :notebook_file
  has_neighbors :embedding
end
