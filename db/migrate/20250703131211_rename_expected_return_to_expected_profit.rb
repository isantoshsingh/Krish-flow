class RenameExpectedReturnToExpectedProfit < ActiveRecord::Migration[8.0]
  def change
    rename_column :lease_snapshots, :expected_return, :expected_profit
  end
end
