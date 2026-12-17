class CreateBookMerges < ActiveRecord::Migration[8.0]
  def change
    create_table :book_merges do |t|
      # No foreign keys: the merged book is gone, and the record must outlive later merges.
      t.integer :survivor_id, null: false
      t.integer :merged_book_id, null: false
      t.json :merged_book_snapshot, null: false
      t.json :survivor_before, null: false
      t.references :merged_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :book_merges, :survivor_id
    add_index :book_merges, :merged_book_id, unique: true
  end
end
