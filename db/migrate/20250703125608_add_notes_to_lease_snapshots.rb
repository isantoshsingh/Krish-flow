class AddNotesToLeaseSnapshots < ActiveRecord::Migration[8.0]
  def change
    add_column :lease_snapshots, :notes, :text
  end
end
