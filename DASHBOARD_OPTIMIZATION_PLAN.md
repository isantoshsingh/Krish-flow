# Dashboard Performance Optimization Plan

## Performance Issues Identified

### 1. N+1 Query Problems
- **PortfolioAnalyticsService**: Loads all leases with payments, then iterates calling model methods
- **Performance Alerts**: Loads all active leases, then calls expensive methods on each
- **XIRR Calculations**: Individual cash flow calculations for each lease

### 2. Inefficient Database Queries
- Multiple separate queries for the same data
- No aggregation at database level
- Lack of strategic SQL JOINs and subqueries

### 3. Memory-Intensive Operations
- Loading large collections into memory for Ruby processing
- No pagination or limiting of expensive operations
- Complex calculations on every page load

## Optimization Strategy

### Phase 1: Database Query Optimization (Immediate - 80% improvement)

#### 1.1 Replace N+1 Queries with SQL Aggregations
```ruby
# BEFORE (N+1):
active_leases.sum { |l| l.total_payments }

# AFTER (Single Query):
LeaseSnapshot.active
  .joins(:payments)
  .group('lease_snapshots.id')
  .sum('payments.amount')
```

#### 1.2 Optimize Dashboard Stats with Single Query
```ruby
# Replace 6 separate queries with 1 comprehensive query
dashboard_stats = LeaseSnapshot.active
  .for_financial_year(@current_fy)
  .joins("LEFT JOIN payments ON payments.lease_snapshot_id = lease_snapshots.id")
  .select(
    'COUNT(DISTINCT lease_snapshots.id) as leased_lands',
    'SUM(DISTINCT lease_snapshots.investment_amount) as total_investment',
    'SUM(DISTINCT lease_snapshots.expected_return) as expected_returns',
    'COALESCE(SUM(payments.amount), 0) as received_payments'
  ).first
```

#### 1.3 Implement Scoped Alert Queries
```ruby
# Replace memory-intensive operations with database queries
overdue_count = LeaseSnapshot.active
  .where('start_date <= ?', 450.days.ago)
  .count

high_outstanding_count = LeaseSnapshot.active
  .joins(:payments)
  .group('lease_snapshots.id')
  .having('(SUM(lease_snapshots.investment_amount) + SUM(lease_snapshots.expected_return) - COALESCE(SUM(payments.amount), 0)) > ?', 100000)
  .count
```

### Phase 2: Caching Strategy (Medium-term - 60% additional improvement)

#### 2.1 Fragment Caching for Dashboard Components
```ruby
# Cache expensive portfolio analytics
cache_key = "portfolio_summary/#{LeaseSnapshot.maximum(:updated_at)}/#{Payment.maximum(:updated_at)}"
@portfolio_summary = Rails.cache.fetch(cache_key, expires_in: 1.hour) do
  PortfolioAnalyticsService.generate_portfolio_summary
end
```

#### 2.2 Counter Caches for Common Aggregations
```ruby
# Add counter caches to avoid COUNT queries
class LeaseSnapshot < ApplicationRecord
  belongs_to :land, counter_cache: :lease_snapshots_count
  has_many :payments, dependent: :destroy, counter_cache: true
end
```

#### 2.3 Materialized View for Dashboard Stats
```sql
-- Create materialized view for dashboard metrics
CREATE MATERIALIZED VIEW dashboard_stats AS
SELECT 
  ls.financial_year,
  COUNT(ls.id) as total_leases,
  SUM(ls.investment_amount) as total_investment,
  SUM(ls.expected_return) as total_expected,
  COALESCE(SUM(p.amount), 0) as total_received,
  COUNT(DISTINCT ls.farmer_id) as unique_farmers
FROM lease_snapshots ls
LEFT JOIN payments p ON p.lease_snapshot_id = ls.id
WHERE ls.status = 'active'
GROUP BY ls.financial_year;
```

### Phase 3: Background Processing (Long-term - Consistent performance)

#### 3.1 Background Jobs for Analytics
```ruby
# Calculate expensive analytics in background
class PortfolioAnalyticsJob < ApplicationJob
  def perform
    summary = PortfolioAnalyticsService.generate_portfolio_summary
    Rails.cache.write("portfolio_summary", summary, expires_in: 4.hours)
  end
end

# Schedule every hour
PortfolioAnalyticsJob.set(wait: 1.hour).perform_later
```

#### 3.2 Precomputed Performance Metrics
```ruby
# Add columns to lease_snapshots for expensive calculations
class AddPrecomputedMetricsToLeaseSnapshots < ActiveRecord::Migration[8.0]
  def change
    add_column :lease_snapshots, :total_payments_cache, :decimal, default: 0
    add_column :lease_snapshots, :xirr_cache, :decimal
    add_column :lease_snapshots, :performance_status_cache, :string
    add_column :lease_snapshots, :last_calculated_at, :datetime
    
    add_index :lease_snapshots, :performance_status_cache
    add_index :lease_snapshots, :last_calculated_at
  end
end
```

### Phase 4: Database Optimizations (Infrastructure)

#### 4.1 Strategic Database Indexes
```sql
-- Indexes for common dashboard queries
CREATE INDEX idx_lease_snapshots_status_fy ON lease_snapshots(status, financial_year);
CREATE INDEX idx_payments_lease_amount ON payments(lease_snapshot_id, amount, payment_date);
CREATE INDEX idx_lease_snapshots_dates ON lease_snapshots(start_date, end_date, status);
CREATE INDEX idx_notifications_priority_status ON notifications(priority, status, due_date);
```

#### 4.2 Query Plan Analysis
```sql
-- Analyze slow queries
EXPLAIN ANALYZE SELECT ...;

-- Identify missing indexes
SELECT schemaname, tablename, attname, n_distinct, correlation 
FROM pg_stats 
WHERE tablename IN ('lease_snapshots', 'payments', 'notifications');
```

## Implementation Timeline

### Week 1: Critical Path Optimizations
- [ ] Replace N+1 queries in PortfolioAnalyticsService
- [ ] Optimize dashboard stats calculation
- [ ] Add database indexes for common queries
- [ ] Implement basic fragment caching

### Week 2: Caching Layer
- [ ] Add counter caches
- [ ] Implement dashboard fragment caching
- [ ] Create materialized views for aggregations
- [ ] Background job for analytics

### Week 3: Performance Monitoring
- [ ] Add query performance monitoring
- [ ] Implement cache hit rate tracking
- [ ] Database query optimization
- [ ] Load testing and benchmarking

## Expected Performance Improvements

| Optimization | Load Time Reduction | Query Count Reduction |
|--------------|--------------------|--------------------|
| Phase 1 | 70-80% | 60-70% |
| Phase 2 | Additional 50-60% | Additional 40-50% |
| Phase 3 | Consistent <200ms | Minimal queries |
| Phase 4 | <100ms | Optimal |

## Monitoring and Alerts

### Performance Metrics to Track
- Dashboard load time (target: <500ms)
- Database query count (target: <10 queries)
- Cache hit rates (target: >80%)
- Background job completion time

### Alert Thresholds
- Dashboard load time > 2 seconds
- Query count > 20 per request
- Cache miss rate > 30%
- Background job failures

This optimization plan addresses the immediate performance issues while building a scalable foundation for future growth.