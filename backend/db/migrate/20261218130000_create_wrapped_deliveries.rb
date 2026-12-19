class CreateWrappedDeliveries < ActiveRecord::Migration[8.0]
  def change
    # One row per member, club and year: who was sent a Wrapped email.
    create_table :wrapped_deliveries do |t|
      t.references :user, null: false, foreign_key: true
      t.references :book_club, null: false, foreign_key: true
      t.integer :year, null: false
      t.datetime :claimed_at
      t.datetime :sent_at
      t.timestamps
      t.index [ :user_id, :book_club_id, :year ], unique: true
    end

    add_column :users, :wrapped_emails, :boolean, default: true, null: false

    # On/off switches an admin flips without a deploy.
    create_table :app_settings do |t|
      t.string :key, null: false, index: { unique: true }
      t.boolean :enabled, default: false, null: false
      t.timestamps
    end
  end
end
