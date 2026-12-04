# Registry of Zakat rule ids. Every line item, deduction and exclusion in a
# Zakat::Result cites one of these ids so the UI can explain "which rule was
# used" without computing anything. Rulings follow the Hanbali school as
# summarised in the team's research notes; `source` stays nil until the
# reference is verified, and docs/zakat.md cites the same ids.
module Zakat
  module Rules
    Rule = Data.define(:id, :kind, :source)

    ALL = [
      # Included in zakatable wealth (kind: :asset)
      Rule.new(id: :cash_full, kind: :asset, source: nil),
      Rule.new(id: :gold_stored_market_value, kind: :asset, source: nil),
      Rule.new(id: :silver_stored_market_value, kind: :asset, source: nil),
      Rule.new(id: :stocks_trade_full, kind: :asset, source: nil),
      Rule.new(id: :stocks_long_term_dividends, kind: :asset, source: nil),
      Rule.new(id: :stocks_long_term_full_value, kind: :asset, source: nil),
      Rule.new(id: :crypto_market_value, kind: :asset, source: nil),
      Rule.new(id: :receivable_collectible, kind: :asset, source: nil),
      Rule.new(id: :trade_goods_market_value, kind: :asset, source: nil),

      # Subtracted from zakatable wealth (kind: :deduction)
      Rule.new(id: :debt_due_now, kind: :deduction, source: nil),
      Rule.new(id: :loan_next_12_months, kind: :deduction, source: nil),

      # Left out of the calculation (kind: :exclusion)
      Rule.new(id: :personal_use_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :jewelry_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :rented_property_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :receivable_doubtful_exempt, kind: :exclusion, source: nil),
      Rule.new(id: :deferred_debt_not_deducted, kind: :exclusion, source: nil),
      Rule.new(id: :unsupported_asset_type, kind: :exclusion, source: nil),
      Rule.new(id: :missing_exchange_rate, kind: :exclusion, source: nil),

      # Thresholds, period and method (kind: :threshold)
      Rule.new(id: :rate_2_5_percent, kind: :threshold, source: nil),
      Rule.new(id: :nisab_gold_85g, kind: :threshold, source: nil),
      Rule.new(id: :nisab_silver_595g, kind: :threshold, source: nil),
      Rule.new(id: :nisab_manual_amount, kind: :threshold, source: nil),
      Rule.new(id: :hawl_one_lunar_year, kind: :threshold, source: nil),
      Rule.new(id: :combine_assets_for_nisab, kind: :threshold, source: nil),
      Rule.new(id: :currencies_converted_on_zakat_date, kind: :threshold, source: nil)
    ].freeze

    IDS = ALL.map(&:id).freeze

    def self.find(id)
      ALL.find { |rule| rule.id == id.to_sym }
    end
  end
end
