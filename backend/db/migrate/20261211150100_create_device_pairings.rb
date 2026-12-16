class CreateDevicePairings < ActiveRecord::Migration[8.0]
  def change
    create_table :device_pairings do |t|
      t.string :device_code_digest, null: false
      t.string :user_code, null: false
      t.string :device_name, null: false
      t.references :user, foreign_key: true
      t.integer :status, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :last_polled_at
      t.timestamps
    end
    add_index :device_pairings, :device_code_digest, unique: true
    # A code only has to be unique while someone can still type it in.
    add_index :device_pairings, :user_code, unique: true, where: "status = 0", name: "index_device_pairings_on_pending_user_code"
    add_index :device_pairings, :expires_at
  end
end
