# A book's author as a person, so facts about them (gender, country) are
# stored once and shared by all their books. Books keep their free-text
# `author` string for display and search; Book#sync_authors links them.
class Author < ApplicationRecord
  has_many :book_authors, dependent: :destroy
  has_many :books, through: :book_authors

  # unknown first: it's the default until an admin sets it.
  enum :gender, { unknown: 0, woman: 1, man: 2, nonbinary: 3 }, prefix: :gender

  normalizes :country_code, with: ->(code) { code.strip.upcase.presence }

  validates :name, presence: true
  validates :normalized_name, presence: true, uniqueness: true
  validates :country_code, inclusion: { in: CountryCodes::CODES }, allow_nil: true

  before_validation { self.normalized_name = self.class.normalize(name) }

  def self.normalize(name)
    name.to_s.unicode_normalize(:nfkc).squish.downcase
  end

  def self.for_name(name)
    find_or_create_by!(normalized_name: normalize(name)) { |author| author.name = name.squish }
  rescue ActiveRecord::RecordNotUnique
    find_by!(normalized_name: normalize(name))
  end

  # Moves other's books onto this author, then deletes other (the same
  # person written two ways, e.g. in Ge'ez and Latin script).
  def absorb!(other)
    return if other == self

    transaction do
      other.book_authors.each do |link|
        if book_authors.exists?(book_id: link.book_id)
          link.destroy!
        else
          link.update!(author: self)
        end
      end
      self.gender = other.gender if gender_unknown?
      self.country_code ||= other.country_code
      save!
      other.reload.destroy!
    end
  end
end
