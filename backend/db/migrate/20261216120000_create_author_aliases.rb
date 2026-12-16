class CreateAuthorAliases < ActiveRecord::Migration[8.0]
  def change
    # Other spellings of an author (merged or renamed away), so a book saved
    # with one finds the author instead of creating a new one.
    create_table :author_aliases do |t|
      t.references :author, null: false, foreign_key: true
      t.string :normalized_name, null: false
      t.timestamps
    end
    add_index :author_aliases, :normalized_name, unique: true
  end
end
