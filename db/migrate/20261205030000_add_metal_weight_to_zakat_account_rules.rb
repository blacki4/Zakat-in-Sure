class AddMetalWeightToZakatAccountRules < ActiveRecord::Migration[8.1]
  def change
    # Gold or silver entered by weight is valued at the day's price for that
    # weight and purity instead of by the account balance. metal_owned_since
    # is when it was acquired (nil: owned on every date worked out).
    add_column :zakat_account_rules, :metal_grams, :decimal, precision: 12, scale: 3
    add_column :zakat_account_rules, :metal_owned_since, :date
    add_check_constraint :zakat_account_rules, "metal_grams IS NULL OR metal_grams > 0",
                         name: "chk_zakat_account_rules_metal_grams_positive"
  end
end
