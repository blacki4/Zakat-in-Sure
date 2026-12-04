require "test_helper"

class Zakat::ResultTest < ActiveSupport::TestCase
  setup do
    @today = Date.new(2026, 12, 4)
  end

  test "due result multiplies net zakatable wealth by the rate" do
    result = build_result(status: :due,
      line_items: [ line_item(zakatable: 10_000) ],
      deductions: [ deduction(deducted: 2_000) ])

    assert_equal Money.new(10_000, "USD"), result.total_assets
    assert_equal Money.new(2_000, "USD"), result.total_deductions
    assert_equal Money.new(8_000, "USD"), result.net_zakatable
    assert_equal Money.new(200, "USD"), result.amount_due
  end

  test "amount due is zero below nisab even with wealth" do
    result = build_result(status: :below_nisab, line_items: [ line_item(zakatable: 100) ])

    assert_equal Money.new(0, "USD"), result.amount_due
  end

  test "net zakatable wealth never goes negative" do
    result = build_result(status: :due,
      line_items: [ line_item(zakatable: 100) ],
      deductions: [ deduction(deducted: 500) ])

    assert_equal Money.new(0, "USD"), result.net_zakatable
  end

  test "a foreign currency line keeps its original amount and rate" do
    item = line_item(original: Money.new(36_000, "ILS"), converted: Money.new(10_000, "USD"),
                     fx_rate: BigDecimal("0.2778"), zakatable: 10_000)

    assert_equal "ILS", item.original.currency.iso_code
    assert_equal "USD", item.converted.currency.iso_code
    assert_equal BigDecimal("0.2778"), item.fx_rate
  end

  test "a gold line carries its weight in grams and karat" do
    item = line_item(asset_kind: :gold, rule_id: :gold_stored_market_value,
                     quantity_grams: BigDecimal("100"), karat: 21)

    assert_equal BigDecimal("100"), item.quantity_grams
    assert_equal 21, item.karat
  end

  test "a line can include only part of its value" do
    item = line_item(asset_kind: :stocks_long_term, rule_id: :stocks_long_term_dividends,
                     included_ratio: BigDecimal("0.3"), zakatable: 3_000, converted: Money.new(10_000, "USD"))

    assert_equal BigDecimal("0.3"), item.included_ratio
  end

  test "remaining to nisab is the gap below the nisab, nil once reached" do
    below = build_result(status: :below_nisab, nisab: nisab, line_items: [ line_item(zakatable: 500) ])
    above = build_result(status: :due, nisab: nisab, line_items: [ line_item(zakatable: 1_000) ])

    assert_equal Money.new(95, "USD"), below.remaining_to_nisab
    assert_nil above.remaining_to_nisab
    assert_nil build_result(status: :needs_input).remaining_to_nisab
  end

  test "rule ids lists each rule once in order of first use" do
    result = build_result(status: :due,
      nisab: nisab,
      line_items: [ line_item, line_item(rule_id: :cash_full) ],
      deductions: [ deduction ],
      exclusions: [ Zakat::Result::Exclusion.new(account_id: "a3", account_name: "Home", reason: :exempt_personal_use, rule_id: :personal_use_exempt) ])

    assert_equal %i[cash_full loan_next_12_months personal_use_exempt nisab_silver_595g], result.rule_ids
  end

  test "rejects unknown status, asset kind, rule id and ratio" do
    assert_raises(ArgumentError) { build_result(status: :maybe) }
    assert_raises(ArgumentError) { line_item(asset_kind: :diamonds) }
    assert_raises(ArgumentError) { line_item(rule_id: :made_up) }
    assert_raises(ArgumentError) { line_item(included_ratio: 1.5) }
  end

  test "every registered rule id is unique and findable" do
    assert_equal Zakat::Rules::IDS.uniq, Zakat::Rules::IDS
    assert_equal :cash_full, Zakat::Rules.find("cash_full").id
  end

  private
    def build_result(status:, **attrs)
      Zakat::Result.new(status: status, currency: "USD", as_of: @today, **attrs)
    end

    def line_item(**attrs)
      zakatable = attrs.delete(:zakatable) || 1_000
      Zakat::Result::LineItem.new(
        account_id: "a1", account_name: "Checking", asset_kind: :cash,
        original: Money.new(zakatable, "USD"), converted: Money.new(zakatable, "USD"),
        valued_on: @today, included_ratio: 1, zakatable: Money.new(zakatable, "USD"),
        rule_id: :cash_full, **attrs
      )
    end

    def deduction(deducted: 1_000)
      Zakat::Result::Deduction.new(
        account_id: "a2", account_name: "Car loan",
        original: Money.new(deducted, "USD"), converted: Money.new(deducted, "USD"),
        valued_on: @today, deducted: Money.new(deducted, "USD"), rule_id: :loan_next_12_months
      )
    end

    def nisab
      Zakat::Result::Nisab.new(
        standard: :silver, grams: 595, price_per_gram: Money.new(1, "USD"),
        price_currency: "USD", price_date: @today, value: Money.new(595, "USD"), rule_id: :nisab_silver_595g
      )
    end
end
