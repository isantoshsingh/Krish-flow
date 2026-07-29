class NotificationsController < ApplicationController
  before_action :set_notification, only: [:show, :acknowledge, :dismiss]

  def index
    @notifications = Notification.includes(lease_snapshot: [:land, :farmer])
                                .recent
                                .page(params[:page])
                                .per(20)
    
    # Filter by status if provided
    @notifications = @notifications.where(status: params[:status]) if params[:status].present?
    
    # Filter by priority if provided  
    @notifications = @notifications.where(priority: params[:priority]) if params[:priority].present?
    
    # Filter by type if provided
    @notifications = @notifications.by_type(params[:type]) if params[:type].present?

    @pending_count = Notification.pending.count
    @high_priority_count = Notification.high_priority.pending.count
    @overdue_count = Notification.overdue.pending.count
  end

  def show
    @lease_snapshot = @notification.lease_snapshot
    @termination_summary = @lease_snapshot.termination_summary if @notification.notification_type.include?("completion")
  end

  def acknowledge
    @notification.acknowledge!
    redirect_to notifications_path, notice: "Notification acknowledged."
  end

  def dismiss
    @notification.dismiss!
    redirect_to notifications_path, notice: "Notification dismissed."
  end

  def bulk_acknowledge
    notification_ids = params[:notification_ids] || []
    Notification.where(id: notification_ids).update_all(
      status: "acknowledged",
      updated_at: Time.current
    )
    
    redirect_to notifications_path, notice: "#{notification_ids.length} notifications acknowledged."
  end

  def bulk_dismiss
    notification_ids = params[:notification_ids] || []
    Notification.where(id: notification_ids).update_all(
      status: "dismissed", 
      updated_at: Time.current
    )
    
    redirect_to notifications_path, notice: "#{notification_ids.length} notifications dismissed."
  end

  def generate_all
    NotificationService.check_all_leases!
    redirect_to notifications_path, notice: "Notifications generated for all active leases."
  end

  private

  def set_notification
    @notification = Notification.find(params[:id])
  end
end
