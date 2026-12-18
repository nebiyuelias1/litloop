# A book's author as a person, so facts about them (gender, country) are
# stored once and shared by all their books. Books keep their free-text
# `author` string for display and search; Book#sync_authors links them.
class Author < ApplicationRecord
  has_many :book_authors, dependent: :destroy
  has_many :books, through: :book_authors
  has_many :aliases, class_name: "AuthorAlias", dependent: :destroy

  # unknown first: it's the default until an admin sets it.
  enum :gender, { unknown: 0, woman: 1, man: 2, nonbinary: 3 }, prefix: :gender

  normalizes :country_code, with: ->(code) { code.strip.upcase.presence }

  validates :name, presence: true
  validates :normalized_name, presence: true, uniqueness: true
  validates :country_code, inclusion: { in: CountryCodes::CODES }, allow_nil: true

  before_validation { self.normalized_name = self.class.normalize(name) }
  after_save :remember_old_name, if: :saved_change_to_normalized_name?

  def self.normalize(name)
    name.to_s.unicode_normalize(:nfkc).squish.downcase
  end

  # The author with this name, or who was merged or renamed from it.
  def self.known(name)
    normalized = normalize(name)
    find_by(normalized_name: normalized) || AuthorAlias.find_by(normalized_name: normalized)&.author
  end

  def self.for_name(name)
    known(name) || find_or_create_by!(normalized_name: normalize(name)) { |author| author.name = name.squish }
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
    # Someone else created the same author since the lookup; the index or the
    # uniqueness validation catches it.
    raise if e.is_a?(ActiveRecord::RecordInvalid) && !e.record.errors.of_kind?(:normalized_name, :taken)

    find_by!(normalized_name: normalize(name))
  end

  # Moves other's books onto this author, then deletes other (the same
  # person written two ways, e.g. in Ge'ez and Latin script). Books saved
  # later with other's name link here too.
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
      other.aliases.update_all(author_id: id)
      other.reload.destroy!
      AuthorAlias.create!(author: self, normalized_name: other.normalized_name)
    end
  end

  private

  def remember_old_name
    # A real author's name beats an alias.
    AuthorAlias.where(normalized_name: normalized_name).delete_all
    old_name = normalized_name_before_last_save
    aliases.create!(normalized_name: old_name) if old_name.present?
  end
end
