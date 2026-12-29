class PaperFile < ApplicationRecord
  belongs_to :paper

  def editable?
    %w[.bib .cls .md .sty .tex .txt].include?(File.extname(path).downcase)
  end
end
