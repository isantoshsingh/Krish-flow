# XIRR (Internal Rate of Return) Calculator
# Calculates the annualized return rate for irregular cash flows
module XirrCalculator
  extend ActiveSupport::Concern

  # Calculate XIRR for a series of cash flows
  # @param cash_flows [Array<Array>] Array of [amount, date] pairs
  # @param guess [Float] Initial guess for the rate (default: 0.1 for 10%)
  # @return [Float] XIRR as a decimal (0.17 = 17%)
  def self.calculate(cash_flows, guess: 0.1)
    return 0.0 if cash_flows.empty? || cash_flows.length < 2

    # Validate cash flows
    return 0.0 unless valid_cash_flows?(cash_flows)

    # Sort cash flows by date
    sorted_flows = cash_flows.sort_by { |_, date| date }

    # Newton-Raphson method to find the rate
    rate = guess
    max_iterations = 100
    tolerance = 1e-6

    max_iterations.times do |iteration|
      npv = net_present_value(sorted_flows, rate)
      npv_derivative = net_present_value_derivative(sorted_flows, rate)

      # Check for convergence on NPV being close to zero
      break if npv.abs < tolerance

      # Avoid division by zero or very small derivatives
      break if npv_derivative.abs < tolerance

      new_rate = rate - (npv / npv_derivative)
      
      # Check for convergence on rate change
      break if (new_rate - rate).abs < tolerance

      rate = new_rate
      
      # Prevent infinite or unrealistic rates
      rate = [[-0.999, rate].max, 100.0].min
      
      # If rate becomes very negative, try different approach
      if rate < -0.9 && iteration > 10
        rate = guess * (iteration / 10.0)
      end
    end

    # Return a reasonable rate (between -99% and 10000%)
    [[rate, -0.99].max, 100.0].min
  end

  # Calculate Net Present Value for given rate
  def self.net_present_value(cash_flows, rate)
    base_date = cash_flows.first[1]
    
    cash_flows.sum do |amount, date|
      days_diff = (date - base_date).to_f
      years_diff = days_diff / 365.25
      amount / ((1 + rate) ** years_diff)
    end
  end

  # Calculate derivative of NPV with respect to rate
  def self.net_present_value_derivative(cash_flows, rate)
    base_date = cash_flows.first[1]
    
    cash_flows.sum do |amount, date|
      days_diff = (date - base_date).to_f
      years_diff = days_diff / 365.25
      -years_diff * amount / ((1 + rate) ** (years_diff + 1))
    end
  end

  # Validate cash flow data
  def self.valid_cash_flows?(cash_flows)
    return false if cash_flows.empty?
    
    # Must have at least one positive and one negative cash flow
    has_positive = cash_flows.any? { |amount, _| amount > 0 }
    has_negative = cash_flows.any? { |amount, _| amount < 0 }
    
    has_positive && has_negative
  end

  # Calculate simple annualized return for comparison
  def self.simple_annualized_return(initial_investment, total_returns, days)
    return 0.0 if initial_investment <= 0 || days <= 0
    
    years = days / 365.25
    return 0.0 if years <= 0
    
    total_value = initial_investment + total_returns
    return 0.0 if total_value <= 0
    
    ((total_value.to_f / initial_investment.to_f) ** (1.0 / years)) - 1
  end
end