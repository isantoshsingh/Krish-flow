
class Payment < ApplicationRecord
  belongs_to :lease_snapshot

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :payment_date, presence: true
  validates :mode, presence: true, inclusion: { in: %w[cash upi bank_transfer] }
  validates :payment_type, presence: true, inclusion: { in: %w[return_payment principal_recovery] }

  scope :recent, -> { order(payment_date: :desc) }
  scope :by_mode, ->(mode) { where(mode: mode) }
  scope :by_payment_type, ->(type) { where(payment_type: type) }
  scope :return_payments, -> { where(payment_type: "return_payment") }
  scope :principal_recoveries, -> { where(payment_type: "principal_recovery") }
  scope :in_date_range, ->(start_date, end_date) { where(payment_date: start_date..end_date) }

  def mode_display
    mode.humanize
  end

  def payment_type_display
    case payment_type
    when "return_payment"
      "Return Payment"
    when "principal_recovery"
      "Principal Recovery"
    else
      payment_type.humanize
    end
  end

  def is_return_payment?
    payment_type == "return_payment"
  end

  def is_principal_recovery?
    payment_type == "principal_recovery"
  end
end
