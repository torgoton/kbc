class CreatePushSubscriptions < ActiveRecord::Migration[8.1]
  def change
    # One row per browser, owned by its login: signing out removes it.
    create_table :push_subscriptions do |t|
      t.references :session, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :endpoint, null: false, index: { unique: true }
      t.string :p256dh, null: false
      t.string :auth, null: false
      t.jsonb :events, null: false, default: []
      t.timestamps
    end
  end
end
