class NotificationService
  def self.check_all_leases!
    LeaseSnapshot.active.find_each do |lease|
      check_lease_notifications(lease)
    end
  end

  def self.check_lease_notifications(lease)
    check_outstanding_payments(lease)
    check_lease_anniversary(lease)
    check_performance_alerts(lease)
    check_completion_eligibility(lease)
  end

  private

  def self.check_outstanding_payments(lease)
    return unless lease.is_ongoing?

    # Check for outstanding return payments
    if lease.outstanding_return > 0
      check_outstanding_return(lease)
    end

    # Check for outstanding investment recovery
    if lease.outstanding_investment > 0
      check_outstanding_investment(lease)
    end
  end

  def self.check_outstanding_return(lease)
    # Don't create duplicate notifications
    return if lease.notifications.pending.by_type("outstanding_return").exists?

    days_since_start = (Date.current - lease.start_date).to_i

    # Create notification based on how long the lease has been running
    priority, due_date = case days_since_start
    when 0..90
      [ "low", lease.start_date + 120.days ]  # Give 4 months initially
    when 91..180
      [ "medium", Date.current + 30.days ]
    when 181..270
      [ "high", Date.current + 15.days ]
    else
      [ "critical", Date.current + 7.days ]
    end

    lease.notifications.create!(
      notification_type: "outstanding_return",
      title: "Outstanding Return Payment - #{lease.land.location}",
      message: "Return payment of ₹#{lease.outstanding_return.to_i} is pending for #{lease.financial_year} lease.",
      priority: priority,
      due_date: due_date,
      amount_due: lease.outstanding_return,
      payment_type: "return_payment"
    )
  end

  def self.check_outstanding_investment(lease)
    # Only alert for investment recovery after return is paid or significantly overdue
    return unless lease.outstanding_return <= (lease.expected_return * 0.5) ||
                  (Date.current - lease.start_date).to_i > 365

    return if lease.notifications.pending.by_type("outstanding_investment").exists?

    lease.notifications.create!(
      notification_type: "outstanding_investment",
      title: "Investment Recovery Pending - #{lease.land.location}",
      message: "Investment recovery of ₹#{lease.outstanding_investment.to_i} is pending for #{lease.financial_year} lease.",
      priority: "medium",
      due_date: Date.current + 60.days,
      amount_due: lease.outstanding_investment,
      payment_type: "principal_recovery"
    )
  end

  def self.check_lease_anniversary(lease)
    return unless lease.start_date

    # Check if lease anniversary is approaching (within 30 days)
    days_to_anniversary = days_until_anniversary(lease)
    return unless days_to_anniversary <= 30 && days_to_anniversary >= 0

    # Don't create duplicate anniversary notifications
    return if lease.notifications.by_type("lease_anniversary")
                  .where("created_at > ?", 60.days.ago).exists?

    next_fy = next_financial_year(lease.financial_year)

    lease.notifications.create!(
      notification_type: "lease_anniversary",
      title: "Lease Anniversary - #{lease.land.location}",
      message: "Lease anniversary approaching. Consider renewal for #{next_fy}. " \
               "Current outstanding: ₹#{lease.total_outstanding.to_i}",
      priority: "medium",
      due_date: anniversary_date(lease)
    )
  end

  def self.check_performance_alerts(lease)
    return unless lease.cash_flows.length >= 3  # Need sufficient data

    performance_status = lease.performance_status
    return unless performance_status == "underperforming"

    # Don't spam performance alerts
    return if lease.notifications.by_type("performance_alert")
                  .where("created_at > ?", 30.days.ago).exists?

    xirr = lease.xirr_percentage
    expected = lease.profit_percentage

    lease.notifications.create!(
      notification_type: "performance_alert",
      title: "Performance Alert - #{lease.land.location}",
      message: "Lease performance (#{xirr}% XIRR) is below expected return (#{expected}%). " \
               "Review payment schedule or consider early termination.",
      priority: "high",
      due_date: Date.current + 14.days
    )
  end

  def self.check_completion_eligibility(lease)
    return unless lease.is_fully_paid?
    return if lease.notifications.by_type("lease_completion_eligible").exists?

    lease.notifications.create!(
      notification_type: "lease_completion_eligible",
      title: "Lease Ready for Completion - #{lease.land.location}",
      message: "All payments received (₹#{lease.total_payments.to_i}). " \
               "Lease can be marked as completed.",
      priority: "medium",
      due_date: Date.current + 7.days
    )
  end

  # Helper methods
  def self.days_until_anniversary(lease)
    anniversary = anniversary_date(lease)
    (anniversary - Date.current).to_i
  end

  def self.anniversary_date(lease)
    # Financial year anniversary (March 31st)
    start_year = lease.start_date.year
    if lease.start_date.month >= 4
      Date.new(start_year + 1, 3, 31)
    else
      Date.new(start_year, 3, 31)
    end
  end

  def self.next_financial_year(current_fy)
    start_year = current_fy.split("-").first.to_i
    "#{start_year + 1}-#{start_year + 2}"
  end

  # Batch operations
  def self.send_pending_notifications!
    Notification.pending.find_each do |notification|
      notification.send_notification!
    end
  end

  def self.cleanup_old_notifications!
    # Remove old dismissed notifications
    Notification.where(status: "dismissed")
                .where("created_at < ?", 90.days.ago)
                .delete_all

    # Remove old acknowledged notifications
    Notification.where(status: "acknowledged")
                .where("created_at < ?", 180.days.ago)
                .delete_all
  end
end
