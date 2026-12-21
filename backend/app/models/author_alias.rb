# Another spelling of an author's name (see Author.known).
class AuthorAlias < ApplicationRecord
  belongs_to :author

  validates :normalized_name, presence: true, uniqueness: true
end
