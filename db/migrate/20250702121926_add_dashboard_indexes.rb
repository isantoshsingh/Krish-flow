class AddDashboardIndexes < ActiveRecord::Migration[8.0]
  def change
    # Indexes for common dashboard queries
    add_index :lease_snapshots, [:status, :financial_year], name: 'idx_lease_snapshots_status_fy'
    add_index :lease_snapshots, [:status, :start_date], name: 'idx_lease_snapshots_status_start_date'
    add_index :lease_snapshots, [:farmer_id, :status], name: 'idx_lease_snapshots_farmer_status'
    
    # Composite index for payments with lease snapshots
    add_index :payments, [:lease_snapshot_id, :payment_type, :amount], name: 'idx_payments_lease_type_amount'
    add_index :payments, [:payment_date, :payment_type], name: 'idx_payments_date_type'
    
    # Notification indexes for dashboard alerts
    add_index :notifications, [:status, :priority, :due_date], name: 'idx_notifications_status_priority_date'
    
    # Land ownership index
    add_index :lands, :landowner_id, name: 'idx_lands_landowner'
  end
end
