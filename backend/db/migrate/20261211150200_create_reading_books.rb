# E-books read on a linked device (KOReader), separate from the shared Book
# catalogue: they are identified by a checksum of the file on the device and
# described by whatever metadata the file carries, per member.
class CreateReadingBooks < ActiveRecord::Migration[8.0]
  def change
    create_table :reading_books do |t|
      t.references :user, null: false, foreign_key: true
      t.string :book_key, null: false
      t.string :title
      t.string :authors
      t.string :series
      t.float :series_index
      t.string :language
      t.integer :page
      t.integer :total_pages
      t.float :percent
      t.datetime :first_read_at
      t.datetime :last_read_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :reading_books, [ :user_id, :book_key ], unique: true
    add_index :reading_books, [ :user_id, :last_read_at ]

    create_table :reading_events do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :reading_book, null: false, foreign_key: true
      t.references :api_token, foreign_key: true
      t.string :client_id, null: false
      t.string :event, null: false
      t.integer :page
      t.integer :total_pages
      t.float :percent
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :reading_events, [ :user_id, :client_id ], unique: true
    add_index :reading_events, [ :user_id, :occurred_at ]

    create_table :reading_highlights do |t|
      t.references :reading_book, null: false, foreign_key: true, index: false
      t.string :koreader_created, null: false
      t.text :text
      t.text :note
      t.string :chapter
      t.integer :page
      t.string :color
      t.timestamps
    end
    add_index :reading_highlights, [ :reading_book_id, :koreader_created ], unique: true
  end
end
