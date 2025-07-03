class LeaseTerminationService
  def self.terminate_lease(lease_snapshot, termination_type: "normal", reason: nil, notes: nil)
    case termination_type
    when "normal"
      normal_termination(lease_snapshot, reason, notes)
    when "forced"
      forced_termination(lease_snapshot, reason, notes)
    else
      raise ArgumentError, "Invalid termination type: #{termination_type}"
    end
  end

  def self.can_terminate_normally?(lease_snapshot)
    lease_snapshot.is_fully_paid? && lease_snapshot.total_outstanding <= 0
  end

  def self.termination_summary(lease_snapshot)
    {
      can_terminate_normally: can_terminate_normally?(lease_snapshot),
      total_outstanding: lease_snapshot.total_outstanding,
      outstanding_investment: lease_snapshot.outstanding_investment,
      outstanding_return: lease_snapshot.outstanding_return,
      total_received: lease_snapshot.total_payments,
      lease_duration_days: lease_snapshot.lease_duration_days,
      performance_summary: lease_snapshot.performance_summary,
      xirr: lease_snapshot.xirr_percentage
    }
  end

  private

  def self.normal_termination(lease_snapshot, reason, notes)
    unless can_terminate_normally?(lease_snapshot)
      raise StandardError, "Cannot terminate normally: Outstanding amount ₹#{lease_snapshot.total_outstanding}"
    end

    ActiveRecord::Base.transaction do
      # Update lease snapshot
      lease_snapshot.update!(
        status: "completed",
        end_date: Date.current,
        notes: build_termination_notes(lease_snapshot, "normal", reason, notes)
      )

      # Create completion notification
      create_termination_notification(lease_snapshot, "normal")

      # Clear any pending notifications
      clear_pending_notifications(lease_snapshot)
    end

    lease_snapshot
  end

  def self.forced_termination(lease_snapshot, reason, notes)
    ActiveRecord::Base.transaction do
      outstanding_amount = lease_snapshot.total_outstanding

      # Update lease snapshot
      lease_snapshot.update!(
        status: "completed",
        end_date: Date.current,
        notes: build_termination_notes(lease_snapshot, "forced", reason, notes)
      )

      # Create forced termination notification
      create_termination_notification(lease_snapshot, "forced", outstanding_amount)

      # Clear any pending notifications
      clear_pending_notifications(lease_snapshot)

      # Log the loss if there's outstanding amount
      if outstanding_amount > 0
        log_outstanding_amount(lease_snapshot, outstanding_amount, reason)
      end
    end

    lease_snapshot
  end

  def self.build_termination_notes(lease_snapshot, termination_type, reason, notes)
    termination_notes = []

    termination_notes << "#{termination_type.capitalize} termination on #{Date.current}"
    termination_notes << "Total payments received: ₹#{lease_snapshot.total_payments}"
    termination_notes << "XIRR: #{lease_snapshot.xirr_percentage}%"
    termination_notes << "Duration: #{lease_snapshot.lease_duration_days} days"

    if termination_type == "forced"
      outstanding = lease_snapshot.total_outstanding
      termination_notes << "Outstanding amount at termination: ₹#{outstanding}"
    end

    termination_notes << "Reason: #{reason}" if reason.present?
    termination_notes << "Notes: #{notes}" if notes.present?

    # Append to existing notes if any
    existing_notes = lease_snapshot.notes.to_s
    all_notes = [ existing_notes, termination_notes.join("\n") ].reject(&:blank?).join("\n\n")

    all_notes
  end

  def self.create_termination_notification(lease_snapshot, termination_type, outstanding_amount = 0)
    if termination_type == "normal"
      lease_snapshot.notifications.create!(
        notification_type: "lease_completion_eligible",
        title: "Lease Completed Successfully - #{lease_snapshot.land.location}",
        message: "Lease completed with all payments received. " \
                 "Total: ₹#{lease_snapshot.total_payments}, " \
                 "XIRR: #{lease_snapshot.xirr_percentage}%",
        priority: "low",
        status: "sent",
        sent_at: Time.current
      )
    else
      lease_snapshot.notifications.create!(
        notification_type: "performance_alert",
        title: "Lease Force Terminated - #{lease_snapshot.land.location}",
        message: "Lease terminated with ₹#{outstanding_amount} outstanding. " \
                 "Consider legal action or write-off procedures.",
        priority: "critical",
        status: "sent",
        sent_at: Time.current,
        amount_due: outstanding_amount
      )
    end
  end

  def self.clear_pending_notifications(lease_snapshot)
    lease_snapshot.notifications.pending.update_all(
      status: "dismissed",
      updated_at: Time.current
    )
  end

  def self.log_outstanding_amount(lease_snapshot, outstanding_amount, reason)
    # This could be expanded to integrate with accounting systems
    Rails.logger.warn "Outstanding amount recorded: ₹#{outstanding_amount} " \
                      "for lease #{lease_snapshot.id} (#{lease_snapshot.land.location}). " \
                      "Reason: #{reason}"
  end

  # Bulk operations
  def self.identify_eligible_for_completion
    LeaseSnapshot.active.select(&:is_fully_paid?)
  end

  def self.identify_candidates_for_forced_termination(criteria = {})
    overdue_days = criteria[:overdue_days] || 365
    min_outstanding = criteria[:min_outstanding] || 50000

    cutoff_date = Date.current - overdue_days.days

    LeaseSnapshot.active
                 .where("start_date <= ?", cutoff_date)
                 .select do |lease|
                   lease.total_outstanding >= min_outstanding
                 end
  end

  def self.generate_termination_report(lease_snapshot)
    summary = termination_summary(lease_snapshot)

    {
      lease_info: {
        id: lease_snapshot.id,
        land_location: lease_snapshot.land.location,
        farmer_name: lease_snapshot.farmer.name,
        financial_year: lease_snapshot.financial_year,
        start_date: lease_snapshot.start_date,
        duration_days: summary[:lease_duration_days]
      },
      financial_summary: {
        investment_amount: lease_snapshot.investment_amount,
        expected_return: lease_snapshot.expected_return,
        total_expected: lease_snapshot.investment_amount + lease_snapshot.expected_return,
        total_received: summary[:total_received],
        outstanding_investment: summary[:outstanding_investment],
        outstanding_return: summary[:outstanding_return],
        total_outstanding: summary[:total_outstanding]
      },
      performance_metrics: {
        xirr: summary[:xirr],
        actual_return_percentage: lease_snapshot.actual_return_percentage,
        expected_return_percentage: lease_snapshot.profit_percentage,
        performance_vs_expected: summary[:xirr] - lease_snapshot.profit_percentage,
        payment_frequency: lease_snapshot.payments.count,
        avg_payment_amount: lease_snapshot.payments.average(:amount)
      },
      termination_eligibility: {
        can_terminate_normally: summary[:can_terminate_normally],
        completion_percentage: ((summary[:total_received] /
                                (lease_snapshot.investment_amount + lease_snapshot.expected_return)) * 100).round(2),
        recommendation: termination_recommendation(lease_snapshot, summary)
      }
    }
  end

  def self.termination_recommendation(lease_snapshot, summary)
    if summary[:can_terminate_normally]
      "Ready for normal termination - all payments received"
    elsif summary[:total_outstanding] <= 10000
      "Consider normal termination - minimal outstanding amount"
    elsif lease_snapshot.lease_duration_days > 730  # 2 years
      "Consider forced termination - lease overdue beyond 2 years"
    elsif lease_snapshot.performance_status == "underperforming"
      "Monitor closely - performance below expectations"
    else
      "Continue monitoring - within acceptable parameters"
    end
  end
end
