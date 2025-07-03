class AddPaymentTypeToPayments < ActiveRecord::Migration[8.0]
  def change
    add_column :payments, :payment_type, :string, null: false, default: "return_payment"
    add_column :payments, :notes, :text
    
    # Add index for payment_type for better query performance
    add_index :payments, :payment_type
  end
end
