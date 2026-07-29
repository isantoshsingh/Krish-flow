# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @current_fy = current_financial_year
    @stats = calculate_dashboard_stats
    @recent_payments = Payment.includes(lease_snapshot: [:land, :farmer])
                             .recent.limit(10)
    @active_leases = LeaseSnapshot.active
                                 .for_financial_year(@current_fy)
                                 .includes(:land, :farmer)
                                 .limit(10)
    
    # Enhanced analytics (with error handling)
    begin
      if defined?(PortfolioAnalyticsService)
        @portfolio_summary = PortfolioAnalyticsService.generate_portfolio_summary
      else
        @portfolio_summary = generate_basic_portfolio_summary
      end
    rescue => e
      Rails.logger.error "Portfolio analytics error: #{e.message}"
      @portfolio_summary = generate_basic_portfolio_summary
    end
    
    begin
      @pending_notifications = Notification.pending.high_priority.limit(5)
    rescue
      @pending_notifications = []
    end
    
    @performance_alerts = identify_performance_alerts
  end
  
  private
  
  def calculate_dashboard_stats
    # Single comprehensive query for dashboard stats with proper GROUP BY
    dashboard_data = ActiveRecord::Base.connection.execute(
      "SELECT 
        COUNT(DISTINCT ls.id) as leased_lands,
        SUM(DISTINCT ls.investment_amount) as total_investment,
        SUM(DISTINCT ls.expected_profit) as expected_profits,
        COALESCE(SUM(p.amount), 0) as received_payments
       FROM lease_snapshots ls
       LEFT JOIN payments p ON p.lease_snapshot_id = ls.id
       WHERE ls.status = 'active' AND ls.financial_year = '#{@current_fy}'"
    ).first

    # Separate simple counts
    basic_counts = ActiveRecord::Base.connection.execute(
      "SELECT 
        (SELECT COUNT(*) FROM lands) as total_lands,
        (SELECT COUNT(DISTINCT farmer_id) FROM lease_snapshots WHERE status = 'active') as total_farmers,
        (SELECT COUNT(DISTINCT landowner_id) FROM lands) as total_landowners"
    ).first
    
    {
      total_lands: basic_counts['total_lands'].to_i,
      leased_lands: dashboard_data['leased_lands'].to_i,
      total_investment: dashboard_data['total_investment'].to_f,
      expected_profits: dashboard_data['expected_profits'].to_f,
      received_payments: dashboard_data['received_payments'].to_f,
      total_expected_return: dashboard_data['total_investment'].to_f + dashboard_data['expected_profits'].to_f,
      outstanding_amount: (dashboard_data['total_investment'].to_f + dashboard_data['expected_profits'].to_f) - dashboard_data['received_payments'].to_f,
      total_farmers: basic_counts['total_farmers'].to_i,
      total_landowners: basic_counts['total_landowners'].to_i
    }
  end

  def identify_performance_alerts
    alerts = []
    
    # Single optimized query for all alert conditions
    alert_stats = ActiveRecord::Base.connection.execute(
      "SELECT 
        COUNT(CASE WHEN ((ls.investment_amount + ls.expected_profit) <= COALESCE(payment_totals.total_payments, 0)) THEN 1 END) as completion_eligible,
        COUNT(CASE WHEN (CURRENT_DATE - ls.start_date) > 450 THEN 1 END) as overdue,
        COUNT(CASE WHEN ((COALESCE(payment_totals.total_payments, 0) / NULLIF(ls.investment_amount, 0)) < 0.8) THEN 1 END) as underperforming
       FROM lease_snapshots ls
       LEFT JOIN (
         SELECT lease_snapshot_id, SUM(amount) as total_payments
         FROM payments 
         GROUP BY lease_snapshot_id
       ) payment_totals ON payment_totals.lease_snapshot_id = ls.id
       WHERE ls.status = 'active'"
    ).first
    
    # Build alerts based on counts
    completion_eligible = alert_stats['completion_eligible'].to_i
    overdue = alert_stats['overdue'].to_i
    underperforming = alert_stats['underperforming'].to_i
    
    if completion_eligible > 0
      alerts << {
        type: "completion_eligible",
        count: completion_eligible,
        message: "#{completion_eligible} leases are eligible for completion",
        priority: "medium"
      }
    end
    
    if overdue > 0
      alerts << {
        type: "overdue",
        count: overdue,
        message: "#{overdue} leases are significantly overdue",
        priority: "high"
      }
    end
    
    if underperforming > 0
      alerts << {
        type: "underperforming",
        count: underperforming,
        message: "#{underperforming} leases are underperforming expectations",
        priority: "medium"
      }
    end
    
    alerts
  end

  def generate_basic_portfolio_summary
    active_leases = LeaseSnapshot.active
    completed_leases = LeaseSnapshot.where(status: "completed")
    
    {
      overview: {
        total_leases: {
          active: active_leases.count,
          completed: completed_leases.count,
          total: active_leases.count + completed_leases.count
        },
        investment_summary: {
          active_investment: active_leases.sum(:investment_amount),
          active_expected_profits: active_leases.sum(:expected_profit),
          total_deployed: active_leases.sum(:investment_amount) + completed_leases.sum(:investment_amount)
        }
      },
      message: "Basic portfolio summary (enhanced analytics loading...)"
    }
  end

  def current_financial_year
    today = Date.current
    if today.month >= 4
      "#{today.year}-#{today.year + 1}"
    else
      "#{today.year - 1}-#{today.year}"
    end
  end
end