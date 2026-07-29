require "test_helper"

class XirrCalculatorTest < ActiveSupport::TestCase
  test "should calculate XIRR for simple cash flows" do
    # Investment: -100,000 on day 0, return +17,000 after 365 days
    cash_flows = [
      [-100000, Date.current],
      [17000, Date.current + 365.days]
    ]
    
    xirr = XirrCalculator.calculate(cash_flows)
    
    # Should be approximately 17% (0.17)
    assert_in_delta 0.17, xirr, 0.01
  end

  test "should calculate XIRR for multiple payments" do
    # Investment: -300,000 on day 0
    # Payments: +25,000 every 3 months for a year, then +300,000 principal recovery
    cash_flows = [
      [-300000, Date.current],
      [25000, Date.current + 90.days],
      [25000, Date.current + 180.days],
      [25000, Date.current + 270.days],
      [25000, Date.current + 360.days],
      [300000, Date.current + 365.days]
    ]
    
    xirr = XirrCalculator.calculate(cash_flows)
    
    # Total return: 100,000 (4 * 25,000) on 300,000 investment
    # Should be approximately 33% annual return
    assert_operator xirr, :>, 0.25
    assert_operator xirr, :<, 0.40
  end

  test "should return zero for invalid cash flows" do
    # No positive cash flows
    invalid_flows = [
      [-100000, Date.current],
      [-50000, Date.current + 100.days]
    ]
    
    xirr = XirrCalculator.calculate(invalid_flows)
    assert_equal 0.0, xirr
  end

  test "should return zero for insufficient cash flows" do
    # Only one cash flow
    insufficient_flows = [[-100000, Date.current]]
    
    xirr = XirrCalculator.calculate(insufficient_flows)
    assert_equal 0.0, xirr
  end

  test "should calculate simple annualized return" do
    initial_investment = 100000
    total_returns = 17000
    days = 365
    
    annualized_return = XirrCalculator.simple_annualized_return(
      initial_investment, total_returns, days
    )
    
    # (117,000 / 100,000) ^ (1/1) - 1 = 0.17
    assert_in_delta 0.17, annualized_return, 0.01
  end

  test "should handle different time periods in annualized return" do
    initial_investment = 100000
    total_returns = 17000
    days = 730  # 2 years
    
    annualized_return = XirrCalculator.simple_annualized_return(
      initial_investment, total_returns, days
    )
    
    # Should be approximately 8.2% annual return for 2 years
    assert_in_delta 0.082, annualized_return, 0.01
  end

  test "should validate cash flows correctly" do
    # Valid cash flows (has both positive and negative)
    valid_flows = [[-100000, Date.current], [117000, Date.current + 365.days]]
    assert XirrCalculator.valid_cash_flows?(valid_flows)
    
    # Invalid cash flows (only negative)
    invalid_flows = [[-100000, Date.current], [-50000, Date.current + 365.days]]
    assert_not XirrCalculator.valid_cash_flows?(invalid_flows)
    
    # Invalid cash flows (only positive)
    invalid_flows2 = [[100000, Date.current], [50000, Date.current + 365.days]]
    assert_not XirrCalculator.valid_cash_flows?(invalid_flows2)
    
    # Empty flows
    assert_not XirrCalculator.valid_cash_flows?([])
  end
end