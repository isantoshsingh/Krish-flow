# Payment Classification System Guide

## Overview

The KrishFlow payment classification system distinguishes between two fundamental types of payments in agricultural land leasing:

1. **Return Payments** - Money received towards expected returns on investment
2. **Principal Recovery** - Money received towards recovering the initial investment amount

This distinction enables accurate financial tracking, ROI calculations, and supports real-world agricultural investment scenarios where partial principal recovery affects future return calculations.

## Business Logic

### Core Concepts

#### Investment Structure
```
Initial Investment: ₹3,00,000
Expected Return: ₹51,000 (17% annually)
Total Expected: ₹3,51,000
```

#### Payment Classification Impact
- **Return Payment (₹51,000)**: Applied to expected return obligation
- **Principal Recovery (₹1,00,000)**: Reduces outstanding investment to ₹2,00,000
- **Next Year's Return**: Calculated on remaining ₹2,00,000 = ₹34,000 (17%)

### Real-World Scenarios

#### Scenario 1: Standard Return Payment
```ruby
# Investment: ₹300,000, Expected Return: ₹51,000
lease_snapshot.investment_amount = 300000
lease_snapshot.expected_profit = 51000

# Farmer pays ₹25,000 as return payment
payment = Payment.create!(
  lease_snapshot: lease_snapshot,
  amount: 25000,
  payment_type: "return_payment"
)

# Results:
lease_snapshot.outstanding_investment  # => 300,000 (unchanged)
lease_snapshot.outstanding_return      # => 26,000 (51,000 - 25,000)
lease_snapshot.total_outstanding       # => 326,000
```

#### Scenario 2: Partial Principal Recovery
```ruby
# Same lease as above
# Farmer returns ₹100,000 of principal
payment = Payment.create!(
  lease_snapshot: lease_snapshot,
  amount: 100000,
  payment_type: "principal_recovery"
)

# Results:
lease_snapshot.outstanding_investment  # => 200,000 (300,000 - 100,000)
lease_snapshot.outstanding_return      # => 51,000 (unchanged)
lease_snapshot.total_outstanding       # => 251,000

# For next year's lease on same land:
# New expected return should be calculated on ₹200,000, not ₹300,000
```

#### Scenario 3: Mixed Payments
```ruby
# Return payment
Payment.create!(
  lease_snapshot: lease_snapshot,
  amount: 30000,
  payment_type: "return_payment"
)

# Principal recovery  
Payment.create!(
  lease_snapshot: lease_snapshot,
  amount: 50000,
  payment_type: "principal_recovery"
)

# Results:
lease_snapshot.total_return_payments      # => 30,000
lease_snapshot.total_principal_recoveries # => 50,000
lease_snapshot.outstanding_investment     # => 250,000
lease_snapshot.outstanding_return         # => 21,000
lease_snapshot.actual_return_percentage   # => 10.0% (30,000/300,000)
```

## Technical Implementation

### Database Schema

#### Payments Table Enhancement
```sql
-- Migration: AddPaymentTypeToPayments
ALTER TABLE payments 
ADD COLUMN payment_type VARCHAR NOT NULL DEFAULT 'return_payment',
ADD COLUMN notes TEXT,
ADD INDEX idx_payments_payment_type (payment_type);

-- Valid payment_type values
CHECK payment_type IN ('return_payment', 'principal_recovery')
```

#### LeaseSnapshots Table Enhancement
```sql  
-- Migration: MakeEndDateNullableInLeaseSnapshots
ALTER TABLE lease_snapshots 
MODIFY COLUMN end_date DATE NULL;
```

### Model Methods

#### Payment Model
```ruby
class Payment < ApplicationRecord
  # Validations
  validates :payment_type, inclusion: { in: %w[return_payment principal_recovery] }
  
  # Scopes
  scope :return_payments, -> { where(payment_type: "return_payment") }
  scope :principal_recoveries, -> { where(payment_type: "principal_recovery") }
  scope :by_payment_type, ->(type) { where(payment_type: type) }
  
  # Helper methods
  def is_return_payment?
    payment_type == "return_payment"
  end
  
  def is_principal_recovery?
    payment_type == "principal_recovery"
  end
  
  def payment_type_display
    case payment_type
    when "return_payment" then "Return Payment"
    when "principal_recovery" then "Principal Recovery"
    end
  end
end
```

#### LeaseSnapshot Model
```ruby
class LeaseSnapshot < ApplicationRecord
  # Outstanding amount calculations
  def total_return_payments
    payments.return_payments.sum(:amount)
  end
  
  def total_principal_recoveries
    payments.principal_recoveries.sum(:amount)
  end
  
  def outstanding_investment
    investment_amount - total_principal_recoveries
  end
  
  def outstanding_return
    expected_profit - total_return_payments
  end
  
  def total_outstanding
    outstanding_investment + outstanding_return
  end
  
  # Payment status tracking
  def is_return_fully_paid?
    outstanding_return <= 0
  end
  
  def is_investment_fully_recovered?
    outstanding_investment <= 0
  end
  
  def is_fully_paid?
    total_outstanding <= 0
  end
  
  # Performance metrics
  def actual_return_percentage
    return 0 if investment_amount.zero?
    (total_return_payments / investment_amount * 100).round(2)
  end
  
  def investment_recovery_percentage
    return 0 if investment_amount.zero?
    (total_principal_recoveries / investment_amount * 100).round(2)
  end
end
```

## User Interface Integration

### Payment Form Enhancement

#### Payment Type Selection
```erb
<%= form.select :payment_type,
      options_for_select([
        ['Return Payment', 'return_payment'],
        ['Principal Recovery', 'principal_recovery']
      ], payment.payment_type || 'return_payment'),
      {},
      { class: "form-select", id: "payment_type_select" } %>
```

#### Dynamic Outstanding Display
```javascript
function updateOutstandingInfo() {
  const paymentType = paymentTypeSelect.value;
  const outstandingReturn = <%= @lease_snapshot.outstanding_return %>;
  const outstandingInvestment = <%= @lease_snapshot.outstanding_investment %>;
  
  if (paymentType === 'return_payment') {
    showOutstandingReturn(outstandingReturn);
  } else if (paymentType === 'principal_recovery') {
    showOutstandingInvestment(outstandingInvestment);
  }
}
```

### Lease Summary Enhancement
```erb
<div class="payment-summary">
  <div class="outstanding-amounts">
    <strong>Outstanding Return:</strong> ₹<%= number_with_delimiter(@lease_snapshot.outstanding_return) %><br>
    <strong>Outstanding Investment:</strong> ₹<%= number_with_delimiter(@lease_snapshot.outstanding_investment) %>
  </div>
  
  <div class="payment-progress">
    <strong>Return Progress:</strong> <%= @lease_snapshot.return_payment_percentage %>%<br>
    <strong>Recovery Progress:</strong> <%= @lease_snapshot.investment_recovery_percentage %>%
  </div>
</div>
```

## API Documentation

### Payment Creation Endpoint
```ruby
# POST /lands/:land_id/lease_snapshots/:lease_snapshot_id/payments
{
  "payment": {
    "amount": 25000,
    "payment_date": "2025-07-02",
    "mode": "upi",
    "payment_type": "return_payment",  # or "principal_recovery"
    "notes": "First quarter return payment"
  }
}
```

### Response with Outstanding Calculations
```json
{
  "payment": {
    "id": 123,
    "amount": 25000,
    "payment_type": "return_payment",
    "payment_date": "2025-07-02"
  },
  "lease_snapshot": {
    "outstanding_investment": 300000,
    "outstanding_return": 26000,
    "total_outstanding": 326000,
    "return_payment_percentage": 49.02,
    "investment_recovery_percentage": 0.0
  }
}
```

## Testing Guidelines

### Model Testing
```ruby
test "should calculate outstanding amounts correctly" do
  lease = create_lease(investment: 100000, expected_profit: 17000)
  
  # Add return payment
  lease.payments.create!(amount: 8000, payment_type: "return_payment")
  
  # Add principal recovery  
  lease.payments.create!(amount: 25000, payment_type: "principal_recovery")
  
  assert_equal 75000, lease.outstanding_investment
  assert_equal 9000, lease.outstanding_return
  assert_equal 84000, lease.total_outstanding
end
```

### Controller Testing
```ruby
test "should create payment with correct type" do
  post lease_snapshot_payments_path(@lease_snapshot), params: {
    payment: {
      amount: 5000,
      payment_type: "principal_recovery",
      payment_date: Date.current,
      mode: "cash"
    }
  }
  
  payment = Payment.last
  assert_equal "principal_recovery", payment.payment_type
  assert payment.is_principal_recovery?
end
```

## Migration & Backward Compatibility

### Data Migration Strategy
```ruby
# All existing payments default to "return_payment"
class AddPaymentTypeToPayments < ActiveRecord::Migration[8.0]
  def change
    add_column :payments, :payment_type, :string, 
               null: false, default: "return_payment"
    add_index :payments, :payment_type
  end
end
```

### Backward Compatibility
- ✅ Existing `outstanding_amount` method preserved (returns `total_outstanding`)
- ✅ Existing `payment_percentage` method preserved (returns `return_payment_percentage`)
- ✅ All existing payments automatically classified as "return_payment"
- ✅ No breaking changes to existing API endpoints

## Performance Considerations

### Database Optimization
```sql
-- Indexes for efficient querying
CREATE INDEX idx_payments_payment_type ON payments(payment_type);
CREATE INDEX idx_payments_lease_snapshot_type ON payments(lease_snapshot_id, payment_type);

-- Efficient outstanding amount queries
SELECT 
  lease_snapshot_id,
  SUM(CASE WHEN payment_type = 'return_payment' THEN amount ELSE 0 END) as return_total,
  SUM(CASE WHEN payment_type = 'principal_recovery' THEN amount ELSE 0 END) as recovery_total
FROM payments 
GROUP BY lease_snapshot_id;
```

### Caching Strategy
```ruby
# Consider caching expensive calculations for high-traffic scenarios
class LeaseSnapshot < ApplicationRecord
  def outstanding_investment
    Rails.cache.fetch("lease_#{id}_outstanding_investment", expires_in: 1.hour) do
      investment_amount - total_principal_recoveries
    end
  end
end
```

## Future Enhancements

### XIRR Calculation Foundation
The payment classification system provides the foundation for accurate XIRR calculations:

```ruby
# Cash flows for XIRR calculation
def cash_flows
  flows = [[-investment_amount, start_date]]  # Initial investment (outflow)
  
  payments.each do |payment|
    flows << [payment.amount, payment.payment_date]  # Payments (inflows)
  end
  
  # Add remaining outstanding as final inflow (if lease terminated)
  if end_date.present?
    flows << [total_outstanding, end_date]
  end
  
  flows
end
```

### Notification Integration
```ruby
# Example notification triggers
after_create :check_payment_milestones

def check_payment_milestones
  if outstanding_return <= 0
    notify_return_complete
  elsif outstanding_investment <= 0  
    notify_investment_recovered
  end
end
```

This payment classification system provides the foundation for sophisticated agricultural investment tracking while maintaining simplicity and accuracy in day-to-day operations.