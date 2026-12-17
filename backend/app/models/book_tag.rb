class BookTag < ApplicationRecord
  belongs_to :book
  belongs_to :tag

  # auto: derived from the book's source_categories (see Books::AssignGenres).
  enum :source, { manual: "manual", auto: "auto" }
end
