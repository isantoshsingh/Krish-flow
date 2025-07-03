require "test_helper"

class PaymentTest < ActiveSupport::TestCase
  def setup
    @person_owner = people(:one)
    @person_farmer = people(:two)
    @land = lands(:one)
    @lease_snapshot = LeaseSnapshot.create!(
      land: @land,
      farmer: @person_farmer,
      financial_year: "2024-25",
      investment_amount: 100000,
      expected_return: 120000,
      start_date: Date.current,
      status: "active"
    )
  end

  test "should validate payment_type presence and inclusion" do
    payment = Payment.new(
      lease_snapshot: @lease_snapshot,
      amount: 5000,
      payment_date: Date.current,
      mode: "cash"
    )

    # Should be valid with default payment_type
    assert payment.valid?
    assert_equal "return_payment", payment.payment_type

    # Should be valid with explicit valid payment_type
    payment.payment_type = "principal_recovery"
    assert payment.valid?

    # Should be invalid with invalid payment_type
    payment.payment_type = "invalid_type"
    assert_not payment.valid?
    assert_includes payment.errors[:payment_type], "is not included in the list"
  end

  test "should have correct payment type display" do
    return_payment = Payment.new(payment_type: "return_payment")
    principal_payment = Payment.new(payment_type: "principal_recovery")

    assert_equal "Return Payment", return_payment.payment_type_display
    assert_equal "Principal Recovery", principal_payment.payment_type_display
  end

  test "should have correct payment type helper methods" do
    return_payment = Payment.new(payment_type: "return_payment")
    principal_payment = Payment.new(payment_type: "principal_recovery")

    assert return_payment.is_return_payment?
    assert_not return_payment.is_principal_recovery?

    assert_not principal_payment.is_return_payment?
    assert principal_payment.is_principal_recovery?
  end

  test "should have correct scopes" do
    # Create different types of payments
    return_payment = @lease_snapshot.payments.create!(
      amount: 5000,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    principal_payment = @lease_snapshot.payments.create!(
      amount: 3000,
      payment_date: Date.current,
      mode: "upi",
      payment_type: "principal_recovery"
    )

    # Test scopes
    assert_includes Payment.return_payments, return_payment
    assert_not_includes Payment.return_payments, principal_payment

    assert_includes Payment.principal_recoveries, principal_payment
    assert_not_includes Payment.principal_recoveries, return_payment

    assert_includes Payment.by_payment_type("return_payment"), return_payment
    assert_includes Payment.by_payment_type("principal_recovery"), principal_payment
  end

  test "should validate all required fields" do
    payment = Payment.new

    assert_not payment.valid?
    assert_includes payment.errors[:amount], "can't be blank"
    assert_includes payment.errors[:payment_date], "can't be blank"
    assert_includes payment.errors[:mode], "can't be blank"
    assert_includes payment.errors[:lease_snapshot], "must exist"
  end

  test "should validate amount is positive" do
    payment = Payment.new(
      lease_snapshot: @lease_snapshot,
      amount: -100,
      payment_date: Date.current,
      mode: "cash",
      payment_type: "return_payment"
    )

    assert_not payment.valid?
    assert_includes payment.errors[:amount], "must be greater than 0"
  end

  test "should validate mode inclusion" do
    payment = Payment.new(
      lease_snapshot: @lease_snapshot,
      amount: 5000,
      payment_date: Date.current,
      mode: "invalid_mode",
      payment_type: "return_payment"
    )

    assert_not payment.valid?
    assert_includes payment.errors[:mode], "is not included in the list"

    # Valid modes
    ["cash", "upi", "bank_transfer"].each do |valid_mode|
      payment.mode = valid_mode
      assert payment.valid?, "#{valid_mode} should be a valid mode"
    end
  end
end
