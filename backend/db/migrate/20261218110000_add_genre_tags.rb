# The book admin can only pick tags that exist, so add every genre now instead
# of when a book first gets it. The list is Genres::NAMES as of this migration.
class AddGenreTags < ActiveRecord::Migration[8.0]
  class Tag < ActiveRecord::Base
    self.table_name = "tags"
  end

  NAMES = [
    "Science Fiction & Fantasy", "Historical Fiction", "Mystery & Thriller", "Romance", "Short Stories", "Poetry",
    "Drama", "Children's", "Biography & Memoir", "Religion & Spirituality", "Self-Help", "Psychology", "Philosophy",
    "Politics & Society", "Business", "Health", "Science & Technology", "History", "Law", "Language & Education",
    "Food & Travel", "Fiction"
  ].freeze

  def up
    NAMES.each { |name| Tag.find_or_create_by!(name: name) }
  end

  def down
    # Books may use them by now.
  end
end
