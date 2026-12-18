class AddFirstPublishedYearToBooks < ActiveRecord::Migration[8.0]
  def change
    add_column :books, :first_published_year, :integer
  end
end
