class AddLocationToBookClubs < ActiveRecord::Migration[8.0]
  def change
    # city holds a key from City (e.g. "addis_ababa"), not a display name.
    # NULL means the organizer hasn't said where the club meets.
    add_column :book_clubs, :city, :string
    add_index :book_clubs, :city
    add_column :book_clubs, :online, :boolean, default: false, null: false
  end
end
