class AddMeetupPlaceToBookReads < ActiveRecord::Migration[8.0]
  def change
    add_column :book_reads, :meetup_place_id, :string
    add_column :book_reads, :meetup_address, :string
  end
end
