class MakeEndDateNullableInLeaseSnapshots < ActiveRecord::Migration[8.0]
  def change
    change_column_null :lease_snapshots, :end_date, true
  end
end
