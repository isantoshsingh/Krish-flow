# API & Data Model Changes Documentation

## Overview

This document details all database schema changes, API modifications, and data model enhancements implemented in the KrishFlow payment classification and flexible lease management system.

## Database Schema Changes

### 1. Payments Table Enhancement

#### Migration: AddPaymentTypeToPayments
**File:** `db/migrate/20250702112036_add_payment_type_to_payments.rb`

```sql
-- Added columns
ALTER TABLE payments 
ADD COLUMN payment_type VARCHAR(255) NOT NULL DEFAULT 'return_payment',
ADD COLUMN notes TEXT;

-- Added index for query performance
CREATE INDEX index_payments_on_payment_type ON payments (payment_type);

-- Constraint validation
CHECK (payment_type IN ('return_payment', 'principal_recovery'))
```

**Changes:**
- ✅ `payment_type` field added with default value `'return_payment'`
- ✅ `notes` field added for optional payment descriptions
- ✅ Database index created for efficient payment type filtering
- ✅ All existing payments automatically classified as `'return_payment'`

#### Updated Schema
```ruby
create_table "payments", force: :cascade do |t|
  t.bigint "lease_snapshot_id", null: false
  t.decimal "amount"
  t.date "payment_date"
  t.string "mode"
  t.datetime "created_at", null: false
  t.datetime "updated_at", null: false
  t.string "payment_type", default: "return_payment", null: false  # NEW
  t.text "notes"                                                   # NEW
  t.index ["lease_snapshot_id"], name: "index_payments_on_lease_snapshot_id"
  t.index ["payment_type"], name: "index_payments_on_payment_type"  # NEW
end
```

### 2. LeaseSnapshots Table Enhancement

#### Migration: MakeEndDateNullableInLeaseSnapshots
**File:** `db/migrate/20250702112113_make_end_date_nullable_in_lease_snapshots.rb`

```sql
-- Make end_date nullable for ongoing leases
ALTER TABLE lease_snapshots 
MODIFY COLUMN end_date DATE NULL;
```

**Changes:**
- ✅ `end_date` field made nullable to support ongoing leases
- ✅ Backward compatibility maintained for existing data

#### Updated Schema
```ruby
create_table "lease_snapshots", force: :cascade do |t|
  t.bigint "land_id", null: false
  t.bigint "farmer_id"
  t.string "financial_year"
  t.decimal "investment_amount"
  t.decimal "expected_profit"
  t.date "start_date"
  t.date "end_date"                    # NOW NULLABLE
  t.string "status"
  t.datetime "created_at", null: false
  t.datetime "updated_at", null: false
  t.index ["land_id", "financial_year"], name: "index_lease_snapshots_unique", unique: true
  t.index ["land_id"], name: "index_lease_snapshots_on_land_id"
end
```

## Model Changes

### 1. Payment Model Enhancements

#### New Validations
```ruby
class Payment < ApplicationRecord
  # NEW: Payment type validation
  validates :payment_type, presence: true, 
            inclusion: { in: %w[return_payment principal_recovery] }
  
  # EXISTING: Previous validations maintained
  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :payment_date, presence: true
  validates :mode, presence: true, inclusion: { in: %w[cash upi bank_transfer] }
end
```

#### New Scopes
```ruby
class Payment < ApplicationRecord
  # NEW: Payment type scopes
  scope :by_payment_type, ->(type) { where(payment_type: type) }
  scope :return_payments, -> { where(payment_type: "return_payment") }
  scope :principal_recoveries, -> { where(payment_type: "principal_recovery") }
  
  # EXISTING: Previous scopes maintained
  scope :recent, -> { order(payment_date: :desc) }
  scope :by_mode, ->(mode) { where(mode: mode) }
  scope :in_date_range, ->(start_date, end_date) { where(payment_date: start_date..end_date) }
end
```

#### New Helper Methods
```ruby
class Payment < ApplicationRecord
  # NEW: Payment type helpers
  def payment_type_display
    case payment_type
    when "return_payment" then "Return Payment"
    when "principal_recovery" then "Principal Recovery"
    else payment_type.humanize
    end
  end
  
  def is_return_payment?
    payment_type == "return_payment"
  end
  
  def is_principal_recovery?
    payment_type == "principal_recovery"
  end
  
  # EXISTING: Previous methods maintained
  def mode_display
    mode.humanize
  end
end
```

### 2. LeaseSnapshot Model Enhancements

#### New Outstanding Calculation Methods
```ruby
class LeaseSnapshot < ApplicationRecord
  # NEW: Detailed payment tracking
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
  
  # ENHANCED: Existing method now uses new calculations
  def outstanding_amount
    # Backward compatibility - returns total outstanding
    total_outstanding
  end
end
```

#### New Status Tracking Methods
```ruby
class LeaseSnapshot < ApplicationRecord
  # NEW: Granular payment status tracking
  def is_return_fully_paid?
    outstanding_return <= 0
  end
  
  def is_investment_fully_recovered?
    outstanding_investment <= 0
  end
  
  # ENHANCED: Updated to use new total outstanding calculation
  def is_fully_paid?
    total_outstanding <= 0
  end
  
  # NEW: Lease state tracking
  def is_ongoing?
    status == "active" && end_date.nil?
  end
  
  def is_terminated?
    status == "completed" && end_date.present?
  end
end
```

#### New Performance Metrics
```ruby
class LeaseSnapshot < ApplicationRecord
  # NEW: Enhanced percentage calculations
  def return_payment_percentage
    return 0 if expected_profit.zero?
    (total_return_payments / expected_profit * 100).round(2)
  end
  
  def investment_recovery_percentage
    return 0 if investment_amount.zero?
    (total_principal_recoveries / investment_amount * 100).round(2)
  end
  
  def actual_return_percentage
    return 0 if investment_amount.zero?
    (total_return_payments / investment_amount * 100).round(2)
  end
  
  # ENHANCED: Existing method now uses new return calculation
  def payment_percentage
    # Backward compatibility - returns return payment percentage
    return_payment_percentage
  end
  
  # NEW: Lease duration calculation
  def lease_duration_days
    return 0 unless start_date
    end_date_for_calc = end_date || Date.current
    (end_date_for_calc - start_date).to_i
  end
end
```

#### Updated Validations
```ruby
class LeaseSnapshot < ApplicationRecord
  # UPDATED: End date validation now conditional
  validate :end_date_after_start_date, if: :end_date
  
  # EXISTING: Previous validations maintained
  validate :unique_land_per_financial_year
  validate :land_not_actively_leased
  
  validates :financial_year, presence: true
  validates :investment_amount, presence: true, numericality: { greater_than: 0 }
  validates :expected_profit, presence: true, numericality: { greater_than: 0 }
  validates :start_date, presence: true
  validates :status, presence: true, inclusion: { in: %w[active completed cancelled] }
  
  # REMOVED: end_date presence validation (now optional)
  # validates :end_date, presence: true  # REMOVED
end
```

## API Changes

### 1. Payment Creation Endpoint

#### Request Parameters (Enhanced)
```ruby
# POST /lands/:land_id/lease_snapshots/:lease_snapshot_id/payments
{
  "payment": {
    "amount": 25000,
    "payment_date": "2025-07-02",
    "mode": "upi",
    "payment_type": "return_payment",     # NEW PARAMETER
    "notes": "First quarter payment"     # NEW PARAMETER
  }
}
```

#### Response Format (Enhanced)
```json
{
  "payment": {
    "id": 123,
    "amount": 25000,
    "payment_date": "2025-07-02",
    "mode": "upi",
    "payment_type": "return_payment",
    "payment_type_display": "Return Payment",
    "notes": "First quarter payment",
    "created_at": "2025-07-02T10:30:00Z",
    "updated_at": "2025-07-02T10:30:00Z"
  },
  "lease_snapshot": {
    "id": 456,
    "outstanding_investment": 300000,
    "outstanding_return": 26000,
    "total_outstanding": 326000,
    "return_payment_percentage": 49.02,
    "investment_recovery_percentage": 0.0,
    "actual_return_percentage": 8.33,
    "is_ongoing": true,
    "lease_duration_days": 45
  }
}
```

### 2. LeaseSnapshot Endpoints

#### Enhanced Response Fields
```json
{
  "lease_snapshot": {
    "id": 456,
    "land_id": 789,
    "farmer_id": 101,
    "financial_year": "2024-25",
    "investment_amount": 300000,
    "expected_profit": 51000,
    "start_date": "2024-04-01",
    "end_date": null,                    // NEW: Can be null for ongoing leases
    "status": "active",
    
    // NEW: Enhanced payment tracking
    "total_payments": 80000,
    "total_return_payments": 25000,
    "total_principal_recoveries": 0,
    "outstanding_investment": 300000,
    "outstanding_return": 26000,
    "total_outstanding": 326000,
    
    // NEW: Performance metrics
    "return_payment_percentage": 49.02,
    "investment_recovery_percentage": 0.0,
    "actual_return_percentage": 8.33,
    
    // NEW: Status indicators
    "is_ongoing": true,
    "is_terminated": false,
    "is_return_fully_paid": false,
    "is_investment_fully_recovered": false,
    "is_fully_paid": false,
    "lease_duration_days": 45,
    
    "created_at": "2024-04-01T00:00:00Z",
    "updated_at": "2025-07-02T10:30:00Z"
  }
}
```

### 3. Payment Query Endpoints

#### New Filtering Options
```ruby
# GET /payments?payment_type=return_payment
# GET /payments?payment_type=principal_recovery
# GET /lease_snapshots/:id/payments?payment_type=return_payment

# Controller implementation
def index
  @payments = @lease_snapshot.payments.recent
  @payments = @payments.by_payment_type(params[:payment_type]) if params[:payment_type].present?
end
```

#### Aggregated Payment Data
```ruby
# GET /lease_snapshots/:id/payment_summary
{
  "payment_summary": {
    "total_payments": 80000,
    "return_payments": {
      "total": 25000,
      "count": 3,
      "percentage": 49.02
    },
    "principal_recoveries": {
      "total": 0,
      "count": 0,
      "percentage": 0.0
    },
    "outstanding": {
      "investment": 300000,
      "return": 26000,
      "total": 326000
    }
  }
}
```

## Controller Updates

### 1. PaymentsController

#### Parameter Whitelist Update
```ruby
class PaymentsController < ApplicationController
  private
  
  def payment_params
    # UPDATED: Added payment_type and notes
    params.require(:payment).permit(:amount, :payment_date, :mode, :payment_type, :notes)
  end
  
  # NEW: Enhanced instance variable setup for nested routes
  def set_lease_snapshot
    if params[:land_id]
      @land = Land.find(params[:land_id])
      @lease_snapshot = @land.lease_snapshots.find(params[:lease_snapshot_id])
    else
      @lease_snapshot = LeaseSnapshot.find(params[:lease_snapshot_id])
      @land = @lease_snapshot.land
    end
  end
end
```

### 2. LeaseSnapshotsController

#### Enhanced JSON Responses
```ruby
class LeaseSnapshotsController < ApplicationController
  def show
    respond_to do |format|
      format.html
      format.json { 
        render json: @lease_snapshot.as_json(
          include: {
            payments: {
              only: [:id, :amount, :payment_date, :mode, :payment_type, :notes]
            }
          },
          methods: [
            :outstanding_investment, :outstanding_return, :total_outstanding,
            :return_payment_percentage, :investment_recovery_percentage,
            :actual_return_percentage, :is_ongoing, :is_terminated,
            :lease_duration_days
          ]
        )
      }
    end
  end
end
```

## View Updates

### 1. Payment Forms

#### Enhanced Form Fields
```erb
<!-- NEW: Payment type selection -->
<%= form.select :payment_type,
      options_for_select([
        ['Return Payment', 'return_payment'],
        ['Principal Recovery', 'principal_recovery']
      ], payment.payment_type || 'return_payment'),
      {},
      { class: "form-select" } %>

<!-- NEW: Notes field -->
<%= form.text_area :notes, 
     rows: 3,
     class: "form-control", 
     placeholder: "Optional notes about this payment" %>
```

#### Dynamic Outstanding Display
```erb
<!-- NEW: Payment type specific outstanding amounts -->
<div class="form-text" id="outstanding-info">
  Outstanding Return: ₹<%= number_with_delimiter(@lease_snapshot.outstanding_return) %><br>
  Outstanding Investment: ₹<%= number_with_delimiter(@lease_snapshot.outstanding_investment) %>
</div>
```

### 2. Lease Forms

#### Optional End Date
```erb
<!-- UPDATED: End date now optional -->
<%= form.label :end_date, "Lease End Date (Optional)", class: "form-label" %>
<%= form.date_field :end_date, 
      class: "form-control",
      value: lease_snapshot.end_date %>
<div class="form-text">Leave blank for ongoing lease. Set date only when terminating.</div>
```

## Breaking Changes & Migration Notes

### Breaking Changes: None ✅
All changes maintain backward compatibility:

1. **Existing API endpoints continue to work unchanged**
2. **Default payment_type ensures existing payments remain valid**
3. **Nullable end_date doesn't affect existing leases**
4. **New methods supplement rather than replace existing methods**

### Data Migration Impact

#### Existing Payments
```sql
-- All existing payments automatically get payment_type = 'return_payment'
SELECT payment_type, COUNT(*) FROM payments GROUP BY payment_type;
-- Result: return_payment | <total_existing_payment_count>
```

#### Existing Leases
```sql
-- Existing leases with end_dates remain unchanged
-- New leases can have NULL end_dates for ongoing status
SELECT 
  COUNT(CASE WHEN end_date IS NULL THEN 1 END) as ongoing_leases,
  COUNT(CASE WHEN end_date IS NOT NULL THEN 1 END) as fixed_term_leases
FROM lease_snapshots 
WHERE status = 'active';
```

## Performance Implications

### Database Query Optimization

#### New Indexes
```sql
-- Efficient payment type filtering
CREATE INDEX index_payments_on_payment_type ON payments (payment_type);

-- Composite index for lease-specific payment queries
CREATE INDEX index_payments_on_lease_snapshot_id_and_payment_type 
ON payments (lease_snapshot_id, payment_type);
```

#### Optimized Queries
```sql
-- Outstanding calculation queries are optimized with indexes
SELECT 
  lease_snapshot_id,
  SUM(CASE WHEN payment_type = 'return_payment' THEN amount ELSE 0 END) as return_total,
  SUM(CASE WHEN payment_type = 'principal_recovery' THEN amount ELSE 0 END) as recovery_total
FROM payments 
WHERE lease_snapshot_id IN (...)
GROUP BY lease_snapshot_id;
```

### Memory & Computation

#### Efficient Aggregations
```ruby
# Single query for all payment totals
def payment_totals
  @payment_totals ||= payments.group(:payment_type).sum(:amount)
end

def total_return_payments
  payment_totals['return_payment'] || 0
end

def total_principal_recoveries  
  payment_totals['principal_recovery'] || 0
end
```

This comprehensive enhancement maintains full backward compatibility while providing powerful new payment classification and flexible lease management capabilities.