require "test_helper"

class LeaseSnapshotsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @lease_snapshot = lease_snapshots(:one)
    @land = @lease_snapshot.land
  end

  test "should get index" do
    get lease_snapshots_url
    assert_response :success
  end

  test "should get new" do
    get new_land_lease_snapshot_url(@land)
    assert_response :success
  end

  test "should create lease_snapshot" do
    assert_difference("LeaseSnapshot.count") do
      post land_lease_snapshots_url(@land), params: {
        lease_snapshot: {
          end_date: Date.current + 1.year,
          expected_profit: 25000,
          farmer_id: @lease_snapshot.farmer_id,
          financial_year: "2025-26",
          investment_amount: 100000,
          start_date: Date.current,
          status: "active",
          notes: "Created via test"
        }
      }
    end

    assert_redirected_to land_lease_snapshot_url(@land, LeaseSnapshot.last)
  end

  test "should show lease_snapshot" do
    get lease_snapshot_url(@lease_snapshot)
    assert_response :success
  end

  test "should get edit" do
    get edit_land_lease_snapshot_url(@land, @lease_snapshot)
    assert_response :success
  end

  test "should update lease_snapshot" do
    patch land_lease_snapshot_url(@land, @lease_snapshot), params: {
      lease_snapshot: {
        end_date: @lease_snapshot.end_date,
        expected_profit: @lease_snapshot.expected_profit,
        farmer_id: @lease_snapshot.farmer_id,
        financial_year: @lease_snapshot.financial_year,
        investment_amount: @lease_snapshot.investment_amount,
        start_date: @lease_snapshot.start_date,
        status: @lease_snapshot.status,
        notes: "Updated notes"
      }
    }
    assert_redirected_to land_lease_snapshot_url(@land, @lease_snapshot)
    assert_equal "Updated notes", @lease_snapshot.reload.notes
  end

  test "should destroy lease_snapshot" do
    assert_difference("LeaseSnapshot.count", -1) do
      delete land_lease_snapshot_url(@land, @lease_snapshot)
    end

    assert_redirected_to land_url(@land)
  end
end
