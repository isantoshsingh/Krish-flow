# Lease Lifecycle & Business Logic Guide

## Overview

The KrishFlow lease lifecycle system models real-world agricultural land leasing scenarios where leases continue indefinitely until terminated by mutual agreement or specific conditions. This guide documents the complete lease lifecycle, termination rules, and business logic.

## Lease Lifecycle States

### 1. Active Ongoing Lease
**Characteristics:**
- Status: `"active"`
- End Date: `nil` (no fixed termination date)
- Business Rule: Continues until manually terminated

```ruby
lease = LeaseSnapshot.create!(
  land: land,
  farmer: farmer,
  financial_year: "2024-25",
  investment_amount: 300000,
  expected_profit: 51000,
  start_date: Date.current,
  end_date: nil,  # Ongoing lease
  status: "active"
)

lease.is_ongoing?     # => true
lease.is_terminated?  # => false
```

### 2. Terminated Lease
**Characteristics:**
- Status: `"completed"`
- End Date: Set when termination occurs
- Business Rule: No further payments expected

```ruby
# Terminate lease
lease.update!(
  status: "completed",
  end_date: Date.current
)

lease.is_ongoing?     # => false
lease.is_terminated?  # => true
```

### 3. Cancelled Lease
**Characteristics:**
- Status: `"cancelled"`
- Business Rule: Lease never became active

```ruby
lease = LeaseSnapshot.create!(
  status: "cancelled",
  # ... other attributes
)
```

## Business Rules

### Lease Creation Rules

#### 1. Single Active Lease Per Land
```ruby
# Validation in LeaseSnapshot model
validate :land_not_actively_leased

def land_not_actively_leased
  return unless land_id && status == 'active'
  
  active_lease = LeaseSnapshot.where(
    land_id: land_id,
    status: 'active'
  ).where.not(id: id)
  
  if active_lease.exists?
    errors.add(:land, "is already actively leased and cannot be leased again")
  end
end
```

#### 2. Unique Financial Year Per Land
```ruby
validate :unique_land_per_financial_year

def unique_land_per_financial_year
  existing = LeaseSnapshot.where(
    land_id: land_id,
    financial_year: financial_year
  ).where.not(id: id)
  
  if existing.exists?
    errors.add(:financial_year, "already has a lease for this land")
  end
end
```

### Annual Renewal Logic

#### Same Land, New Financial Year
```ruby
# 2024-25: Farmer A, Investment: 3L, Expected: 51K
lease_2024 = LeaseSnapshot.create!(
  land: land,
  farmer: farmer_a,
  financial_year: "2024-25",
  investment_amount: 300000,
  expected_profit: 51000,
  status: "active"
)

# 2025-26: Different farmer, different amounts
lease_2025 = LeaseSnapshot.create!(
  land: land,
  farmer: farmer_b,  # Can be different farmer
  financial_year: "2025-26",
  investment_amount: 250000,  # Can be different amount
  expected_profit: 42500,     # Adjusted based on recovered principal
  status: "active"
)
```

#### Investment Adjustment Logic
```ruby
# If 1L was recovered from previous year's 3L investment
# Next year's investment should be calculated on remaining 2L
def calculate_next_year_investment(current_lease)
  outstanding_investment = current_lease.outstanding_investment
  expected_return_rate = 0.17  # 17% annual return
  
  {
    investment_amount: outstanding_investment,
    expected_profit: outstanding_investment * expected_return_rate
  }
end
```

## Termination Scenarios

### 1. Normal Termination (Fully Paid)
**Condition:** All amounts fully paid (investment + return)
**Process:** Automatic or manual termination

```ruby
def can_terminate_normally?
  is_fully_paid? && total_outstanding <= 0
end

def terminate_normally!
  return false unless can_terminate_normally?
  
  update!(
    status: "completed",
    end_date: Date.current
  )
end
```

### 2. Forced Termination (Outstanding Amounts)
**Condition:** Termination required despite outstanding amounts
**Process:** Manual termination with outstanding amount recording

```ruby
def force_terminate!(reason: nil)
  update!(
    status: "completed", 
    end_date: Date.current,
    notes: "Forced termination: #{reason}. Outstanding: ₹#{total_outstanding}"
  )
end

# Example usage
lease.force_terminate!(reason: "Farmer defaulted, legal action initiated")
```

### 3. Mid-Year Termination Rules
**Business Rule:** No pro-rated returns
**Logic:** Full payment required regardless of termination timing

```ruby
# Even if terminated mid-year, farmer must pay:
# - Full outstanding investment amount
# - Full expected return for the year

def termination_amount_due
  total_outstanding  # No pro-rating
end
```

## Payment Impact on Lease Status

### Outstanding Amount Tracking
```ruby
class LeaseSnapshot < ApplicationRecord
  # Real-time outstanding calculations
  def outstanding_summary
    {
      investment: outstanding_investment,
      return: outstanding_return,
      total: total_outstanding,
      can_terminate_normally: can_terminate_normally?
    }
  end
  
  # Payment progress tracking
  def payment_progress
    {
      return_percentage: return_payment_percentage,
      investment_recovery_percentage: investment_recovery_percentage,
      overall_completion: 100 - (total_outstanding / (investment_amount + expected_profit) * 100)
    }
  end
end
```

### Automatic Status Updates
```ruby
# After payment creation, check if lease can be completed
class Payment < ApplicationRecord
  after_create :check_lease_completion
  
  private
  
  def check_lease_completion
    if lease_snapshot.is_fully_paid?
      # Notify but don't auto-terminate (manual approval required)
      notify_lease_completion_eligible
    end
  end
end
```

## Business Scenarios

### Scenario 1: Standard Annual Renewal
```ruby
# Year 1: Full cycle
lease_2024 = LeaseSnapshot.create!(
  financial_year: "2024-25",
  investment_amount: 300000,
  expected_profit: 51000,
  status: "active"
)

# Throughout the year: payments received
lease_2024.payments.create!(amount: 51000, payment_type: "return_payment")
lease_2024.payments.create!(amount: 300000, payment_type: "principal_recovery")

# Year 1 completion
lease_2024.terminate_normally!  # Both amounts fully paid

# Year 2: New lease
lease_2025 = LeaseSnapshot.create!(
  financial_year: "2025-26",
  investment_amount: 320000,  # Can increase investment
  expected_profit: 54400,     # 17% of new investment
  status: "active"
)
```

### Scenario 2: Partial Recovery Continuation
```ruby
# Year 1: Partial recovery
lease_2024 = LeaseSnapshot.create!(
  investment_amount: 300000,
  expected_profit: 51000,
  status: "active"
)

# Payments received
lease_2024.payments.create!(amount: 51000, payment_type: "return_payment")     # Full return
lease_2024.payments.create!(amount: 100000, payment_type: "principal_recovery") # Partial recovery

# Outstanding: 200,000 investment
lease_2024.outstanding_investment  # => 200,000

# Year 2: Adjusted for partial recovery
lease_2025 = LeaseSnapshot.create!(
  financial_year: "2025-26",
  investment_amount: 200000,  # Reduced to outstanding amount
  expected_profit: 34000,     # 17% of reduced investment
  status: "active"
)
```

### Scenario 3: Forced Termination
```ruby
# Year 1: Payments stop mid-year
lease_2024 = LeaseSnapshot.create!(
  investment_amount: 300000,
  expected_profit: 51000,
  status: "active"
)

# Partial payments only
lease_2024.payments.create!(amount: 25000, payment_type: "return_payment")

# Outstanding: 276,000 return + 300,000 investment = 576,000 total
lease_2024.total_outstanding  # => 576,000

# Forced termination due to default
lease_2024.force_terminate!(reason: "Farmer stopped payments, pursuing legal action")

# No new lease for this land until situation resolved
```

## Duration Calculations

### Ongoing Lease Duration
```ruby
def lease_duration_days
  return 0 unless start_date
  end_date_for_calc = end_date || Date.current
  (end_date_for_calc - start_date).to_i
end

def lease_duration_display
  if is_ongoing?
    days = (Date.current - start_date).to_i
    "#{days} days (ongoing)"
  else
    days = (end_date - start_date).to_i
    "#{days} days (completed)"
  end
end
```

### Annual Cycle Tracking
```ruby
def financial_year_progress
  fy_start = Date.new(start_date.year, 4, 1)  # April 1st
  fy_end = Date.new(start_date.year + 1, 3, 31)  # March 31st
  
  current_date = Date.current
  if current_date > fy_end
    100  # Financial year completed
  else
    ((current_date - fy_start).to_f / (fy_end - fy_start) * 100).round(2)
  end
end
```

## Validation Rules

### Lease State Validations
```ruby
class LeaseSnapshot < ApplicationRecord
  validate :end_date_after_start_date, if: :end_date
  validate :end_date_only_when_terminated
  validate :active_lease_restrictions
  
  private
  
  def end_date_only_when_terminated
    if end_date.present? && status == "active"
      errors.add(:end_date, "should not be set for ongoing active leases")
    end
  end
  
  def active_lease_restrictions
    if status == "active"
      errors.add(:status, "cannot be active if end_date is set") if end_date.present?
    end
  end
end
```

### Payment Validations
```ruby
class Payment < ApplicationRecord
  validate :payment_amount_not_excessive
  
  private
  
  def payment_amount_not_excessive
    return unless lease_snapshot && amount
    
    case payment_type
    when "return_payment"
      if amount > lease_snapshot.outstanding_return
        errors.add(:amount, "cannot exceed outstanding return amount")
      end
    when "principal_recovery"
      if amount > lease_snapshot.outstanding_investment
        errors.add(:amount, "cannot exceed outstanding investment amount")
      end
    end
  end
end
```

## Reporting & Analytics

### Lease Performance Metrics
```ruby
class LeaseSnapshot < ApplicationRecord
  def performance_metrics
    {
      duration_days: lease_duration_days,
      payments_received: total_payments,
      payment_frequency: payments.count,
      avg_payment_amount: payments.average(:amount),
      return_efficiency: actual_return_percentage,
      recovery_rate: investment_recovery_percentage,
      completion_status: {
        return_complete: is_return_fully_paid?,
        investment_recovered: is_investment_fully_recovered?,
        fully_complete: is_fully_paid?
      }
    }
  end
end
```

### Portfolio Analysis
```ruby
# Aggregate metrics across all leases
class LeaseAnalytics
  def self.portfolio_summary
    active_leases = LeaseSnapshot.active
    
    {
      total_active_leases: active_leases.count,
      total_investment_deployed: active_leases.sum(:investment_amount),
      total_outstanding_investment: active_leases.sum(&:outstanding_investment),
      total_outstanding_returns: active_leases.sum(&:outstanding_return),
      average_return_rate: active_leases.average(&:actual_return_percentage),
      leases_at_risk: active_leases.select { |l| l.total_outstanding > l.investment_amount }
    }
  end
end
```

This lease lifecycle system provides flexible, real-world agricultural lease management while maintaining strict business rules and financial accuracy.