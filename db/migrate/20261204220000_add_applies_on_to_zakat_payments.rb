class AddAppliesOnToZakatPayments < ActiveRecord::Migration[8.1]
  def up
    # The date that decides which year's Zakat a payment counts for: the day it
    # was paid by default, or a past Zakat date when paying an earlier year's
    # Zakat late.
    add_column :zakat_payments, :applies_on, :date
    execute "UPDATE zakat_payments SET applies_on = paid_on"
    change_column_null :zakat_payments, :applies_on, false
    add_index :zakat_payments, [ :family_id, :user_id, :applies_on ]
  end

  def down
    remove_index :zakat_payments, [ :family_id, :user_id, :applies_on ]
    remove_column :zakat_payments, :applies_on
  end
end
