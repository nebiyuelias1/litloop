class AddAiMetadataFieldsToBooks < ActiveRecord::Migration[8.0]
  def change
    # Databases built from an older schema.rb may already have the column
    # without having run this migration (see #164).
    add_column :books, :country_of_origin, :string, if_not_exists: true
  end
end
