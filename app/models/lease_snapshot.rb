
class LeaseSnapshot < ApplicationRecord
  include XirrCalculator
  
  belongs_to :land
  belongs_to :farmer, class_name: "Person"
  has_many :payments, dependent: :destroy
  has_many :notifications, dependent: :destroy

  validates :financial_year, presence: true
  validates :investment_amount, presence: true, numericality: { greater_than: 0 }
  validates :expected_profit, presence: true, numericality: { greater_than: 0 }
  validates :start_date, presence: true
  validates :status, presence: true, inclusion: { in: %w[active completed cancelled] }

  validate :end_date_after_start_date, if: :end_date
  validate :unique_land_per_financial_year
  validate :land_not_actively_leased

  scope :active, -> { where(status: "active") }
  scope :for_financial_year, ->(year) { where(financial_year: year) }
  scope :by_farmer, ->(farmer_id) { where(farmer_id: farmer_id) }

  def total_payments
    payments.sum(:amount)
  end

  def total_return_payments
    payments.return_payments.sum(:amount)
  end

  def total_principal_recoveries
    payments.principal_recoveries.sum(:amount)
  end

  def outstanding_investment
    investment_amount - total_principal_recoveries
  end

  def outstanding_profit
    expected_profit - total_return_payments
  end

  def outstanding_return
    # Backward compatibility alias
    outstanding_profit
  end

  def total_outstanding
    outstanding_investment + outstanding_profit
  end

  def expected_return
    # Total expected return = investment + profit
    investment_amount + expected_profit
  end

  def outstanding_amount
    # Backward compatibility - returns total outstanding
    total_outstanding
  end

  def return_payment_percentage
    return 0 if expected_profit.zero?
    (total_return_payments / expected_profit * 100).round(2)
  end

  def investment_recovery_percentage
    return 0 if investment_amount.zero?
    (total_principal_recoveries / investment_amount * 100).round(2)
  end

  def payment_percentage
    # Backward compatibility - returns return payment percentage
    return_payment_percentage
  end

  def is_fully_paid?
    total_outstanding <= 0
  end

  def is_return_fully_paid?
    outstanding_return <= 0
  end

  def is_investment_fully_recovered?
    outstanding_investment <= 0
  end

  def profit
    # Now expected_profit IS the profit
    expected_profit
  end

  def profit_percentage
    return 0 if investment_amount.zero?
    (expected_profit / investment_amount * 100).round(2)
  end

  def actual_return_percentage
    return 0 if investment_amount.zero?
    (total_return_payments / investment_amount * 100).round(2)
  end

  def is_ongoing?
    status == "active" && end_date.nil?
  end

  def is_terminated?
    status == "completed" && end_date.present?
  end

  def lease_duration_days
    return 0 unless start_date
    end_date_for_calc = end_date || Date.current
    (end_date_for_calc - start_date).to_i
  end

  # XIRR calculation methods
  def cash_flows
    flows = []
    
    # Initial investment as negative cash flow (money going out)
    flows << [-investment_amount, start_date]
    
    # All payments as positive cash flows (money coming in)
    payments.order(:payment_date).each do |payment|
      flows << [payment.amount, payment.payment_date]
    end
    
    # If lease is terminated and there's outstanding amount, include it as final inflow
    if is_terminated? && total_outstanding > 0
      flows << [total_outstanding, end_date]
    end
    
    flows
  end

  def xirr
    return 0.0 unless cash_flows.length >= 2
    XirrCalculator.calculate(cash_flows)
  end

  def xirr_percentage
    (xirr * 100).round(2)
  end

  def annualized_return
    return 0.0 if lease_duration_days <= 0
    XirrCalculator.simple_annualized_return(
      investment_amount, 
      total_return_payments, 
      lease_duration_days
    )
  end

  def annualized_return_percentage
    (annualized_return * 100).round(2)
  end

  # Performance metrics
  def performance_summary
    {
      xirr: xirr_percentage,
      annualized_return: annualized_return_percentage,
      actual_return_rate: actual_return_percentage,
      expected_return_rate: profit_percentage,
      duration_days: lease_duration_days,
      cash_flows_count: cash_flows.length,
      performance_vs_expected: xirr_percentage - profit_percentage
    }
  end

  # Investment performance status
  def performance_status
    return "insufficient_data" if cash_flows.length < 2
    
    performance_diff = xirr_percentage - profit_percentage
    
    case performance_diff
    when -Float::INFINITY..-5
      "underperforming"
    when -5..5
      "on_track"
    else
      "outperforming"
    end
  end

  # Termination methods
  def can_terminate_normally?
    LeaseTerminationService.can_terminate_normally?(self)
  end

  def terminate!(termination_type: "normal", reason: nil, notes: nil)
    LeaseTerminationService.terminate_lease(self, 
      termination_type: termination_type, 
      reason: reason, 
      notes: notes)
  end

  def termination_summary
    LeaseTerminationService.termination_summary(self)
  end

  def termination_report
    LeaseTerminationService.generate_termination_report(self)
  end

  # Notification methods
  def generate_notifications!
    NotificationService.check_lease_notifications(self)
  end

  def pending_notifications
    notifications.pending.recent
  end

  def high_priority_notifications
    notifications.high_priority.recent
  end

  private

  def end_date_after_start_date
    return unless start_date && end_date
    errors.add(:end_date, "must be after start date") if end_date <= start_date
  end

  def unique_land_per_financial_year
    existing = LeaseSnapshot.where(
      land_id: land_id,
      financial_year: financial_year
    ).where.not(id: id)

    if existing.exists?
      errors.add(:financial_year, "already has a lease for this land")
    end
  end

  def land_not_actively_leased
    return unless land_id && status == "active"

    active_lease = LeaseSnapshot.where(
      land_id: land_id,
      status: "active"
    ).where.not(id: id)

    if active_lease.exists?
      errors.add(:land, "is already actively leased and cannot be leased again")
    end
  end
end
