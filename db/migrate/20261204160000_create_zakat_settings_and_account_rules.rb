class CreateZakatSettingsAndAccountRules < ActiveRecord::Migration[8.1]
  def change
    # One row per user: Zakat is a personal obligation computed from the
    # accounts that user can access, so two members of a family can hold
    # different settings. Scoped to the family like every other table.
    create_table :zakat_settings, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: false

      t.integer :hijri_month
      t.integer :hijri_day
      t.string :nisab_standard, null: false, default: "gold"
      t.integer :nisab_gold_karat, null: false, default: 24
      t.string :nisab_source, null: false, default: "metal_price"
      t.decimal :manual_nisab_amount, precision: 19, scale: 4
      t.string :manual_nisab_currency
      t.string :debt_mode, null: false, default: "due_now"
      t.string :long_term_stocks_mode, null: false, default: "dividends_only"

      t.timestamps
    end

    add_index :zakat_settings, [ :family_id, :user_id ], unique: true
    add_check_constraint :zakat_settings, "hijri_month IS NULL OR hijri_month BETWEEN 1 AND 12", name: "chk_zakat_settings_hijri_month"
    add_check_constraint :zakat_settings, "hijri_day IS NULL OR hijri_day BETWEEN 1 AND 30", name: "chk_zakat_settings_hijri_day"
    add_check_constraint :zakat_settings, "nisab_standard IN ('gold', 'silver')", name: "chk_zakat_settings_nisab_standard"
    add_check_constraint :zakat_settings, "nisab_gold_karat IN (24, 22, 21, 18)", name: "chk_zakat_settings_nisab_gold_karat"
    add_check_constraint :zakat_settings, "nisab_source IN ('metal_price', 'manual_amount')", name: "chk_zakat_settings_nisab_source"
    add_check_constraint :zakat_settings, "debt_mode IN ('due_now', 'none')", name: "chk_zakat_settings_debt_mode"
    add_check_constraint :zakat_settings, "long_term_stocks_mode IN ('dividends_only', 'full_value')", name: "chk_zakat_settings_long_term_stocks_mode"
    add_check_constraint :zakat_settings, "manual_nisab_amount IS NULL OR manual_nisab_amount > 0", name: "chk_zakat_settings_manual_nisab_amount"

    # Optional per-account classification. No row means the default category
    # for the account's type (see ZakatAccountRule.default_category_for).
    create_table :zakat_account_rules, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: { unique: true }
      t.string :category, null: false
      t.integer :gold_karat

      t.timestamps
    end

    add_check_constraint :zakat_account_rules,
      "category IN ('cash', 'gold_stored', 'gold_jewelry', 'silver_stored', 'silver_jewelry', 'stocks_trade', " \
      "'stocks_long_term', 'crypto', 'receivable_collectible', 'receivable_doubtful', 'trade_goods', 'personal_use', " \
      "'debt_due_now', 'debt_deferred', 'excluded')",
      name: "chk_zakat_account_rules_category"
    add_check_constraint :zakat_account_rules, "gold_karat IS NULL OR gold_karat IN (24, 22, 21, 18)", name: "chk_zakat_account_rules_gold_karat"
  end
end
