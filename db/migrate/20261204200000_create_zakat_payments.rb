class CreateZakatPayments < ActiveRecord::Migration[8.1]
  def change
    # A Zakat payment the user records after paying it (Sure moves no money).
    # Payments in the lunar year before a Zakat date, including early ones,
    # are credited against the Zakat due on that date.
    create_table :zakat_payments, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :account, foreign_key: { on_delete: :nullify }, type: :uuid
      t.references :entry, foreign_key: { on_delete: :nullify }, type: :uuid

      t.decimal :amount, precision: 19, scale: 4, null: false
      t.string :currency, null: false
      t.date :paid_on, null: false
      t.string :recipient_kind, null: false
      t.string :recipient_name
      t.string :payment_method, null: false

      t.timestamps
    end

    add_index :zakat_payments, [ :family_id, :user_id, :paid_on ]
    add_check_constraint :zakat_payments, "amount > 0", name: "chk_zakat_payments_amount_positive"
    add_check_constraint :zakat_payments, "recipient_kind IN ('person', 'organization')", name: "chk_zakat_payments_recipient_kind"
    add_check_constraint :zakat_payments, "payment_method IN ('bank_transfer', 'card', 'cash')", name: "chk_zakat_payments_payment_method"
  end
end
