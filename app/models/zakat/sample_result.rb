# Stand-in for Zakat::Calculator while the UI is built: a realistic result
# that exercises every part of the page (foreign currency, gold, a partial
# ratio, a deduction, exclusions). Removed once the calculator is wired in.
module Zakat
  module SampleResult
    extend self

    def build(currency: "USD", as_of: Date.current)
      Result.new(
        status: :due,
        currency: currency,
        as_of: as_of,
        zakat_date: as_of,
        nisab: nisab(currency, as_of),
        line_items: line_items(currency, as_of),
        deductions: deductions(currency, as_of),
        exclusions: exclusions,
        warnings: []
      )
    end

    # Same shape as Zakat::Calculator#monthly_breakdown.
    def monthly_breakdown(currency: "USD", as_of: Date.current, months: 12)
      nisab_value = nisab(currency, as_of).value

      (0...months).map do |offset|
        month_end = (as_of << offset).end_of_month
        month_end = as_of if month_end > as_of
        zakatable = money(6_000 + (months - offset) * 450, currency)

        {
          month_end: month_end,
          zakatable: zakatable,
          estimated_zakat: zakatable >= nisab_value ? zakatable * BigDecimal("0.025") : money(0, currency),
          status: zakatable >= nisab_value ? :due : :below_nisab
        }
      end.reverse
    end

    private
      def line_items(currency, on)
        ils_rate = BigDecimal("0.27")

        [
          item("sample-checking", "Checking", :cash, :cash_full, money(8_200, currency), on),
          Result::LineItem.new(
            account_id: "sample-ils-savings", account_name: "ILS savings", asset_kind: :cash,
            original: money(15_000, "ILS"), converted: money(15_000 * ils_rate, currency), fx_rate: ils_rate,
            valued_on: on, included_ratio: 1, zakatable: money(15_000 * ils_rate, currency), rule_id: :cash_full
          ),
          Result::LineItem.new(
            account_id: "sample-gold", account_name: "Gold coins", asset_kind: :gold,
            original: money(3_920, currency), converted: money(3_920, currency),
            valued_on: on, included_ratio: 1, zakatable: money(3_920, currency),
            rule_id: :gold_stored_market_value, quantity_grams: BigDecimal("40"), karat: 21
          ),
          Result::LineItem.new(
            account_id: "sample-brokerage", account_name: "Long-term brokerage", asset_kind: :stocks_long_term,
            original: money(10_000, currency), converted: money(10_000, currency),
            valued_on: on, included_ratio: BigDecimal("0.03"), zakatable: money(300, currency),
            rule_id: :stocks_long_term_dividends
          ),
          item("sample-crypto", "Crypto wallet", :crypto, :crypto_market_value, money(1_500, currency), on)
        ]
      end

      def deductions(currency, on)
        [
          Result::Deduction.new(
            account_id: "sample-credit-card", account_name: "Credit card",
            original: money(1_100, currency), converted: money(1_100, currency),
            valued_on: on, deducted: money(1_100, currency), rule_id: :debt_due_now
          )
        ]
      end

      def exclusions
        [
          Result::Exclusion.new(account_id: "sample-jewelry", account_name: "Wedding jewelry",
            reason: :exempt_jewelry, rule_id: :jewelry_exempt),
          Result::Exclusion.new(account_id: "sample-car", account_name: "Family car",
            reason: :exempt_personal_use, rule_id: :personal_use_exempt),
          Result::Exclusion.new(account_id: "sample-mortgage", account_name: "Mortgage",
            reason: :deferred_debt, rule_id: :deferred_debt_not_deducted)
        ]
      end

      def nisab(currency, on)
        price = money(98, currency)

        Result::Nisab.new(
          standard: :gold, grams: 85, price_per_gram: price, price_currency: currency,
          price_date: on, value: price * 85, rule_id: :nisab_gold_85g
        )
      end

      def item(id, name, kind, rule_id, amount, on)
        Result::LineItem.new(
          account_id: id, account_name: name, asset_kind: kind,
          original: amount, converted: amount, valued_on: on,
          included_ratio: 1, zakatable: amount, rule_id: rule_id
        )
      end

      def money(amount, currency)
        Money.new(amount, currency)
      end
  end
end
