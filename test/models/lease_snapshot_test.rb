require "test_helper"

class LeaseSnapshotTest < ActiveSupport::TestCase
  def setup
    @person_owner = people(:one)
    @person_farmer = people(:two)
    @land = lands(:one)
  end

  test "should prevent creating active lease when land is already actively leased" do
    # Create first active lease
    first_lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 10000,
      expected_profit: 15000,
      start_date: Date.current,
      end_date: Date.current + 1.year,
      status: "active"
    )

    # Attempt to create second active lease for same land
    second_lease = LeaseSnapshot.new(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 12000,
      expected_profit: 18000,
      start_date: Date.current,
      end_date: Date.current + 1.year,
      status: "active"
    )

    assert_not second_lease.valid?
    assert_includes second_lease.errors[:land], "is already actively leased and cannot be leased again"
  end

  test "should allow creating active lease when existing lease is completed" do
    # Create completed lease
    completed_lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2023-24",
      investment_amount: 10000,
      expected_profit: 15000,
      start_date: Date.current - 1.year,
      end_date: Date.current,
      status: "completed"
    )

    # Should allow creating new active lease
    new_lease = LeaseSnapshot.new(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 12000,
      expected_profit: 18000,
      start_date: Date.current,
      end_date: Date.current + 1.year,
      status: "active"
    )

    assert new_lease.valid?
  end

  test "should allow creating cancelled lease when existing lease is active" do
    # Create active lease
    active_lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 10000,
      expected_profit: 15000,
      start_date: Date.current,
      end_date: Date.current + 1.year,
      status: "active"
    )

    # Should allow creating cancelled lease for different financial year
    cancelled_lease = LeaseSnapshot.new(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2025-26",
      investment_amount: 8000,
      expected_profit: 12000,
      start_date: Date.current,
      end_date: Date.current + 1.year,
      status: "cancelled"
    )

    assert cancelled_lease.valid?
  end

  test "should calculate outstanding amounts correctly" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 120000,
      start_date: Date.current,
      status: "active"
    )

    # Add return payment
    lease.payments.create!(
      amount: 50000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    # Add principal recovery
    lease.payments.create!(
      amount: 30000,
      payment_date: Date.current,
      mode: "upi",
      payment_type: "principal_recovery"
    )

    assert_equal 70000, lease.outstanding_investment
    assert_equal 70000, lease.outstanding_return
    assert_equal 140000, lease.total_outstanding
    assert_equal 50000, lease.total_return_payments
    assert_equal 30000, lease.total_principal_recoveries
  end

  test "should track payment percentages correctly" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 120000,
      start_date: Date.current,
      status: "active"
    )

    # Add payments
    lease.payments.create!(
      amount: 60000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    lease.payments.create!(
      amount: 50000,
      payment_date: Date.current,
      mode: "upi",
      payment_type: "principal_recovery"
    )

    assert_equal 50.0, lease.return_payment_percentage
    assert_equal 50.0, lease.investment_recovery_percentage
    assert_equal 60.0, lease.actual_return_percentage
  end

  test "should identify ongoing and terminated leases" do
    # Ongoing lease (active with no end date)
    ongoing_lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 120000,
      start_date: Date.current,
      status: "active"
    )

    # Terminated lease (completed with end date)
    terminated_lease = LeaseSnapshot.create!(
      land: lands(:two),
      farmer: @person_farmer,
      financial_year: "2023-24",
      investment_amount: 80000,
      expected_profit: 90000,
      start_date: Date.current - 1.year,
      end_date: Date.current,
      status: "completed"
    )

    assert ongoing_lease.is_ongoing?
    assert_not ongoing_lease.is_terminated?

    assert_not terminated_lease.is_ongoing?
    assert terminated_lease.is_terminated?
  end

  test "should handle fully paid status correctly" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 120000,
      start_date: Date.current,
      status: "active"
    )

    # Partially paid
    lease.payments.create!(
      amount: 60000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    assert_not lease.is_fully_paid?
    assert_not lease.is_return_fully_paid?
    assert_not lease.is_investment_fully_recovered?

    # Fully pay return
    lease.payments.create!(
      amount: 60000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    assert_not lease.is_fully_paid?
    assert lease.is_return_fully_paid?
    assert_not lease.is_investment_fully_recovered?

    # Fully recover investment
    lease.payments.create!(
      amount: 100000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "principal_recovery"
    )

    assert lease.is_fully_paid?
    assert lease.is_return_fully_paid?
    assert lease.is_investment_fully_recovered?
  end

  test "should calculate XIRR correctly" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 17000,
      start_date: Date.current - 365.days,
      status: "active"
    )

    # Add payment after 6 months
    lease.payments.create!(
      amount: 8500,
      payment_date: Date.current - 180.days,
      mode: "cash",
      payment_type: "return_payment"
    )

    # Add payment after 12 months  
    lease.payments.create!(
      amount: 8500,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    # Should have cash flows: [-100000, +8500, +8500]
    assert_equal 3, lease.cash_flows.length
    assert_equal(-100000, lease.cash_flows[0][0])
    assert_equal 8500, lease.cash_flows[1][0]
    assert_equal 8500, lease.cash_flows[2][0]

    # XIRR should be positive but less than expected 17%
    xirr = lease.xirr_percentage
    assert_operator xirr, :>, 0
    assert_operator xirr, :<, 17
  end

  test "should track performance status" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 17000,
      start_date: Date.current - 200.days,
      status: "active"
    )

    # No payments yet - insufficient data
    assert_equal "insufficient_data", lease.performance_status

    # Add some payments
    lease.payments.create!(
      amount: 20000,
      payment_date: Date.current - 100.days,
      mode: "cash",
      payment_type: "return_payment"
    )

    # Should now have performance status
    status = lease.performance_status
    assert_includes ["underperforming", "on_track", "outperforming"], status
  end

  test "should calculate termination summary" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 17000,
      start_date: Date.current - 200.days,
      status: "active"
    )

    # Add partial payments
    lease.payments.create!(
      amount: 10000,
      payment_date: Date.current - 100.days,
      mode: "cash",
      payment_type: "return_payment"
    )

    summary = lease.termination_summary
    
    assert_equal false, summary[:can_terminate_normally]
    assert_equal 107000, summary[:total_outstanding]  # 100k investment + 7k remaining return
    assert_equal 100000, summary[:outstanding_investment]
    assert_equal 7000, summary[:outstanding_return]
    assert_equal 10000, summary[:total_received]
    assert summary[:performance_summary].is_a?(Hash)
  end

  test "should support lease termination" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 17000,
      start_date: Date.current - 200.days,
      status: "active"
    )

    # Cannot terminate normally without full payment
    assert_not lease.can_terminate_normally?

    # Add full payments
    lease.payments.create!(
      amount: 17000,
      payment_date: Date.current - 50.days,
      mode: "cash",
      payment_type: "return_payment"
    )

    lease.payments.create!(
      amount: 100000,
      payment_date: Date.current,
      mode: "cash", 
      payment_type: "principal_recovery"
    )

    # Now can terminate normally
    assert lease.can_terminate_normally?

    # Test normal termination
    terminated_lease = lease.terminate!(termination_type: "normal", reason: "All payments received")
    
    assert_equal "completed", terminated_lease.status
    assert_equal Date.current, terminated_lease.end_date
    assert_includes terminated_lease.notes, "Normal termination"
  end

  test "should support forced termination" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 17000,
      start_date: Date.current - 400.days,  # Long overdue
      status: "active"
    )

    # Add minimal payments
    lease.payments.create!(
      amount: 5000,
      payment_date: Date.current - 200.days,
      mode: "cash",
      payment_type: "return_payment"
    )

    # Cannot terminate normally
    assert_not lease.can_terminate_normally?
    assert_equal 112000, lease.total_outstanding

    # Force terminate
    terminated_lease = lease.terminate!(
      termination_type: "forced", 
      reason: "Farmer defaulted, pursuing legal action"
    )

    assert_equal "completed", terminated_lease.status
    assert_equal Date.current, terminated_lease.end_date
    assert_includes terminated_lease.notes, "Forced termination"
    assert_includes terminated_lease.notes, "Outstanding amount at termination: ₹112000"
  end

  test "expected_return is investment plus expected_profit" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 20000,
      start_date: Date.current,
      status: "active",
      notes: "Profit-based lease"
    )

    assert_equal 120000, lease.expected_return
    assert_equal 20000, lease.profit
    assert_equal 20.0, lease.profit_percentage
    assert_equal "Profit-based lease", lease.notes
  end

  test "outstanding_profit tracks return payments against expected profit" do
    lease = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_profit: 20000,
      start_date: Date.current,
      status: "active"
    )

    lease.payments.create!(
      amount: 5000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    assert_equal 15000, lease.outstanding_profit
    assert_equal 15000, lease.outstanding_return
  end
end
