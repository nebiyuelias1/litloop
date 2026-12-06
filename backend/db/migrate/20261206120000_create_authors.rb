class CreateAuthors < ActiveRecord::Migration[8.0]
  def change
    create_table :authors do |t|
      t.string :name, null: false
      # Lower-cased, squished name: one Author per person-as-written.
      t.string :normalized_name, null: false
      t.integer :gender, null: false, default: 0
      # ISO 3166-1 alpha-2, see CountryCodes.
      t.string :country_code
      t.timestamps
    end
    add_index :authors, :normalized_name, unique: true

    create_table :book_authors do |t|
      t.references :book, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: true
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :book_authors, [ :book_id, :author_id ], unique: true
  end
end
