class CreateNotifications < ActiveRecord::Migration[8.0]
  def change
    create_table :notifications do |t|
      t.references :lease_snapshot, null: false, foreign_key: true
      t.string :notification_type, null: false
      t.string :title, null: false
      t.text :message
      t.string :status, null: false, default: "pending"
      t.string :priority, null: false, default: "medium"
      t.date :due_date
      t.datetime :sent_at
      t.decimal :amount_due
      t.string :payment_type

      t.timestamps
    end
    
    add_index :notifications, :notification_type
    add_index :notifications, :status
    add_index :notifications, :due_date
    add_index :notifications, [:lease_snapshot_id, :notification_type]
  end
end
