# The square of the profile photo a member framed in the crop editor, kept
# beside the whole photo so the profile can still show all of it and the
# member can reframe it later without uploading again. Nil shows the centre.
class AddPhotoCropToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :photo_crop, :json
  end
end
