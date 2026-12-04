# Registry of Zakat rule ids. Every line item, deduction and exclusion in a
# Zakat::Result cites one of these ids so the UI can explain "which rule was
# used" without computing anything. `source` stays nil until the reference is
# opened and verified; docs/zakat.md must cite the same ids.
module Zakat
  module Rules
    Rule = Data.define(:id, :kind, :source)

    ALL = [
      # Included in zakatable wealth (kind: :asset)
      Rule.new(id: :cash_full, kind: :asset, source: nil),
      Rule.new(id: :gold_market_value, kind: :asset, source: nil),
      Rule.new(id: :silver_market_value, kind: :asset, source: nil),
      Rule.new(id: :stocks_trade_full, kind: :asset, source: nil),
      Rule.new(id: :stocks_long_term_ratio, kind: :asset, source: nil),
      Rule.new(id: :receivable_collectible, kind: :asset, source: nil),
      Rule.new(id: :property_for_sale_market_value, kind: :asset, source: nil),
      Rule.new(id: :rental_cash_income, kind: :asset, source: nil),

      # Subtracted from zakatable wealth (kind: :deduction)
      Rule.new(id: :debt_due_now, kind: :deduction, source: nil),
      Rule.new(id: :loan_next_12_months, kind: :deduction, source: nil),
      Rule.new(id: :mortgage_next_12_months, kind: :deduction, source: nil),

      # Left out of the calculation (kind: :exclusion)
      Rule.new(id: :primary_home_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :personal_vehicle_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :personal_items_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :unsupported_asset_type, kind: :exclusion, source: nil),

      # Thresholds and period (kind: :threshold)
      Rule.new(id: :rate_2_5_percent, kind: :threshold, source: nil),
      Rule.new(id: :nisab_gold_85g, kind: :threshold, source: nil),
      Rule.new(id: :nisab_silver_595g, kind: :threshold, source: nil),
      Rule.new(id: :hawl_one_lunar_year, kind: :threshold, source: nil)
    ].freeze

    IDS = ALL.map(&:id).freeze

    def self.find(id)
      ALL.find { |rule| rule.id == id.to_sym }
    end
  end
end
