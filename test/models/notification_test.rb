require "test_helper"

class NotificationTest < ActiveSupport::TestCase
  def setup
    @lease_snapshot = lease_snapshots(:one)
  end

  test "should create notification with valid attributes" do
    notification = Notification.new(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Outstanding Return Payment",
      message: "Payment of ₹50,000 is pending",
      priority: "high",
      due_date: Date.current + 30.days,
      amount_due: 50000
    )
    
    assert notification.valid?
    assert notification.save
  end

  test "should validate notification_type inclusion" do
    notification = Notification.new(
      lease_snapshot: @lease_snapshot,
      notification_type: "invalid_type",
      title: "Test",
      priority: "medium"
    )
    
    assert_not notification.valid?
    assert_includes notification.errors[:notification_type], "is not included in the list"
  end

  test "should validate priority inclusion" do
    notification = Notification.new(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Test",
      priority: "invalid_priority"
    )
    
    assert_not notification.valid?
    assert_includes notification.errors[:priority], "is not included in the list"
  end

  test "should validate status inclusion" do
    notification = Notification.new(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Test",
      status: "invalid_status"
    )
    
    assert_not notification.valid?
    assert_includes notification.errors[:status], "is not included in the list"
  end

  test "should have correct default values" do
    notification = Notification.new(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Test"
    )
    
    assert_equal "pending", notification.status
    assert_equal "medium", notification.priority
  end

  test "should identify overdue notifications" do
    overdue_notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "payment_overdue",
      title: "Overdue Payment",
      due_date: Date.current - 5.days
    )
    
    future_notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Future Payment",
      due_date: Date.current + 5.days
    )
    
    assert overdue_notification.overdue?
    assert_not future_notification.overdue?
    assert_includes Notification.overdue, overdue_notification
    assert_not_includes Notification.overdue, future_notification
  end

  test "should update status correctly" do
    notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Test"
    )
    
    # Test acknowledge
    notification.acknowledge!
    assert_equal "acknowledged", notification.status
    
    # Test dismiss
    notification.dismiss!
    assert_equal "dismissed", notification.status
    
    # Test send
    notification.reload
    notification.send_notification!
    assert_equal "sent", notification.status
    assert_not_nil notification.sent_at
  end

  test "should have correct scopes" do
    pending_notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_return",
      title: "Pending",
      status: "pending"
    )
    
    sent_notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "outstanding_investment",
      title: "Sent",
      status: "sent"
    )
    
    high_priority_notification = Notification.create!(
      lease_snapshot: @lease_snapshot,
      notification_type: "performance_alert",
      title: "High Priority",
      priority: "high"
    )
    
    assert_includes Notification.pending, pending_notification
    assert_not_includes Notification.pending, sent_notification
    
    assert_includes Notification.sent, sent_notification
    assert_not_includes Notification.sent, pending_notification
    
    assert_includes Notification.high_priority, high_priority_notification
    assert_not_includes Notification.high_priority, pending_notification
    
    assert_includes Notification.by_type("outstanding_return"), pending_notification
    assert_not_includes Notification.by_type("outstanding_return"), sent_notification
  end

  test "should display correct type and priority" do
    notification = Notification.new(
      notification_type: "outstanding_return",
      priority: "critical"
    )
    
    assert_equal "Outstanding Return Payment", notification.type_display
    assert_equal "danger", notification.priority_color
  end
end
