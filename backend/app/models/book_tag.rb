class BookTag < ApplicationRecord
  belongs_to :book
  belongs_to :tag

  # auto: derived from the book's source_categories (see Books::AssignGenres).
  enum :source, { manual: "manual", auto: "auto" }

  # Only people edit or destroy a BookTag; Books::AssignGenres and Books::Merge
  # skip these callbacks.
  before_update -> { self.source = :manual }, if: -> { tag_id_changed? || book_id_changed? }
  after_update -> { self.class.genre_changed_by_hand(book_id_before_last_save, tag_id_before_last_save) },
    if: -> { saved_change_to_tag_id? || saved_change_to_book_id? }
  after_destroy -> { self.class.genre_changed_by_hand(book_id, tag_id) }, unless: :destroyed_by_association

  # Keeps automatic genres off a book once someone takes one away.
  def self.genre_changed_by_hand(book_id, tag_id)
    Book.where(id: book_id).update_all(genres_curated: true) if Tag.exists?(id: tag_id, name: Genres::NAMES)
  end
end
