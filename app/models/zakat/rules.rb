# Registry of Zakat rule ids. Every line item, deduction and exclusion in a
# Zakat::Result cites one of these ids so the UI can explain "which rule was
# used" without computing anything. Rulings follow the Hanbali school as
# summarised in the team's research notes; docs/zakat.md gives the source for
# each id, and the page's names and descriptions live in the zakat locales.
module Zakat
  module Rules
    Rule = Data.define(:id, :kind)

    ALL = [
      # Included in zakatable wealth (kind: :asset)
      Rule.new(id: :cash_full, kind: :asset),
      Rule.new(id: :gold_stored_market_value, kind: :asset),
      Rule.new(id: :silver_stored_market_value, kind: :asset),
      Rule.new(id: :stocks_trade_full, kind: :asset),
      Rule.new(id: :stocks_long_term_dividends, kind: :asset),
      Rule.new(id: :stocks_long_term_full_value, kind: :asset),
      Rule.new(id: :crypto_market_value, kind: :asset),
      Rule.new(id: :receivable_collectible, kind: :asset),
      Rule.new(id: :trade_goods_market_value, kind: :asset),

      # Subtracted from zakatable wealth (kind: :deduction)
      Rule.new(id: :debt_due_now, kind: :deduction),
      Rule.new(id: :past_zakat_deducted, kind: :deduction),

      # Left out of the calculation (kind: :exclusion)
      Rule.new(id: :personal_use_exempt, kind: :exclusion),
      Rule.new(id: :jewelry_exempt, kind: :exclusion),
      Rule.new(id: :rented_property_exempt, kind: :exclusion),
      Rule.new(id: :receivable_doubtful_exempt, kind: :exclusion),
      Rule.new(id: :deferred_debt_not_deducted, kind: :exclusion),
      Rule.new(id: :unsupported_asset_type, kind: :exclusion),
      Rule.new(id: :missing_exchange_rate, kind: :exclusion),

      # Thresholds, period and method (kind: :threshold)
      Rule.new(id: :rate_2_5_percent, kind: :threshold),
      Rule.new(id: :nisab_gold_85g, kind: :threshold),
      Rule.new(id: :nisab_silver_595g, kind: :threshold),
      Rule.new(id: :nisab_manual_amount, kind: :threshold),
      Rule.new(id: :nisab_announced, kind: :threshold),
      Rule.new(id: :hawl_one_lunar_year, kind: :threshold),
      Rule.new(id: :combine_assets_for_nisab, kind: :threshold),
      Rule.new(id: :currencies_converted_on_zakat_date, kind: :threshold),

      # Payments already made (kind: :payment)
      Rule.new(id: :payments_credited, kind: :payment),
      Rule.new(id: :early_payment_allowed, kind: :payment),
      Rule.new(id: :past_years_owed, kind: :payment)
    ].freeze

    IDS = ALL.map(&:id).freeze

    def self.find(id)
      ALL.find { |rule| rule.id == id.to_sym }
    end
  end
end
