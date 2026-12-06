class CreateBookDuplicateCandidates < ActiveRecord::Migration[8.0]
  def change
    create_table :book_duplicate_candidates do |t|
      # book_id is always the lower id of the pair, so (a, b) and (b, a) can't both exist.
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.references :duplicate, null: false, foreign_key: { to_table: :books, on_delete: :cascade }
      t.float :score, null: false
      t.json :reasons, null: false, default: []
      t.string :status, null: false, default: "pending"
      t.references :reviewed_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :reviewed_at
      t.timestamps
    end
    add_index :book_duplicate_candidates, [ :book_id, :duplicate_id ], unique: true
    add_index :book_duplicate_candidates, [ :status, :score ]
  end
end
