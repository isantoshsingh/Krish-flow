class Notification < ApplicationRecord
  belongs_to :lease_snapshot
  
  validates :notification_type, presence: true, inclusion: { 
    in: %w[outstanding_return outstanding_investment lease_anniversary 
           payment_overdue performance_alert lease_completion_eligible] 
  }
  validates :title, presence: true
  validates :status, presence: true, inclusion: { in: %w[pending sent acknowledged dismissed] }
  validates :priority, presence: true, inclusion: { in: %w[low medium high critical] }
  
  scope :pending, -> { where(status: "pending") }
  scope :sent, -> { where(status: "sent") }
  scope :overdue, -> { where("due_date < ?", Date.current) }
  scope :high_priority, -> { where(priority: ["high", "critical"]) }
  scope :by_type, ->(type) { where(notification_type: type) }
  scope :recent, -> { order(created_at: :desc) }
  
  def overdue?
    due_date.present? && due_date < Date.current
  end
  
  def send_notification!
    update!(status: "sent", sent_at: Time.current)
    # Here you would integrate with email/SMS service
    # For now, just mark as sent
  end
  
  def acknowledge!
    update!(status: "acknowledged")
  end
  
  def dismiss!
    update!(status: "dismissed")
  end
  
  def priority_color
    case priority
    when "critical" then "danger"
    when "high" then "warning"
    when "medium" then "info"
    when "low" then "secondary"
    end
  end
  
  def type_display
    case notification_type
    when "outstanding_return" then "Outstanding Return Payment"
    when "outstanding_investment" then "Outstanding Investment Recovery"
    when "lease_anniversary" then "Lease Anniversary"
    when "payment_overdue" then "Payment Overdue"
    when "performance_alert" then "Performance Alert"
    when "lease_completion_eligible" then "Lease Ready for Completion"
    else notification_type.humanize
    end
  end
end
