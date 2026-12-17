class AddGenreSources < ActiveRecord::Migration[8.0]
  def change
    # Categories exactly as Google Books, Open Library or the catalogue CSV
    # gave them. Genres are derived from these, so the rules can change without
    # asking the sources again.
    add_column :books, :source_categories, :json, default: [], null: false
    # Who tagged the book: "auto" tags are replaced when the genres are derived
    # again, "manual" ones never are. Every tag so far was added by hand.
    add_column :book_tags, :source, :string, default: "manual", null: false
  end
end
