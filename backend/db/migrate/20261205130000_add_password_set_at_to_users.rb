# When the member chose their password. Nil for accounts that only have the
# random password made at Google, Telegram or LINE sign-up: Settings offers
# them an emailed link to set one instead of asking for a current password.
class AddPasswordSetAtToUsers < ActiveRecord::Migration[8.0]
  def up
    add_column :users, :password_set_at, :datetime

    # Accounts with no sign-in provider registered with a password. Accounts
    # linked to Google might have one too, but we can't tell; they start as
    # "not set" and the emailed link works for them either way.
    execute <<~SQL
      UPDATE users SET password_set_at = created_at
      WHERE google_uid IS NULL AND telegram_id IS NULL AND line_id IS NULL
    SQL
  end

  def down
    remove_column :users, :password_set_at
  end
end
