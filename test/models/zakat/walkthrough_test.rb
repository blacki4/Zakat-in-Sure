require "test_helper"

class Zakat::WalkthroughTest < ActiveSupport::TestCase
  setup do
    @today = Date.new(2026, 12, 4)
  end

  test "a due result walks through every step and ends with the amount" do
    steps = walkthrough(result(:due, assets: 10_000, debts: 1_000, exclusions: 1)).steps

    assert_equal %i[counted excluded debts nisab hawl amount], steps.map(&:key)
    assert_equal :pass, step(steps, :nisab).outcome
    assert_equal :pass, step(steps, :hawl).outcome
    assert_equal Money.new(225, "USD"), step(steps, :amount).values[:amount]
    assert_equal @today - 354, step(steps, :hawl).values[:date]
  end

  test "below the nisab stops after the nisab check" do
    steps = walkthrough(result(:below_nisab, assets: 100)).steps

    assert_equal %i[counted debts_none nisab], steps.map(&:key)
    assert_equal :fail, step(steps, :nisab).outcome
  end

  test "an incomplete lunar year fails the hawl step and shows no amount" do
    steps = walkthrough(result(:hawl_incomplete, assets: 10_000)).steps

    assert_equal :fail, step(steps, :hawl).outcome
    assert_nil step(steps, :amount)
  end

  test "a missing nisab is reported as its own step" do
    steps = walkthrough(result(:needs_input, assets: 10_000, nisab: false)).steps

    assert_equal :nisab_unknown, steps.last.key
  end

  test "debts step reflects the debt setting" do
    assert_equal :debts_off, step(walkthrough(result(:due, assets: 10_000), debt_mode: "none").steps, :debts_off).key
  end

  test "each step names the rules whose evidence the page shows" do
    steps = walkthrough(result(:due, assets: 10_000, exclusions: 1)).steps

    assert_includes step(steps, :counted).rule_ids, :cash_full
    assert_includes step(steps, :counted).rule_ids, :combine_assets_for_nisab
    assert_equal [ :personal_use_exempt ], step(steps, :excluded).rule_ids
    assert_equal [ :nisab_gold_85g ], step(steps, :nisab).rule_ids
    assert_equal [ :hawl_one_lunar_year ], step(steps, :hawl).rule_ids
    assert_equal [ :rate_2_5_percent ], step(steps, :amount).rule_ids
    steps.flat_map(&:rule_ids).each { |id| assert_includes Zakat::Rules::IDS, id }
  end

  test "lines the rule leaves out move from counted to left out" do
    result = result(:due, assets: 10_000)
    shares = Zakat::Result::LineItem.new(
      account_id: "a3", account_name: "Brokerage", asset_kind: :stocks_long_term,
      original: Money.new(5_000, "USD"), converted: Money.new(5_000, "USD"), valued_on: @today,
      included_ratio: 0, zakatable: Money.new(0, "USD"), rule_id: :stocks_long_term_dividends
    )
    empty = Zakat::Result::LineItem.new(
      account_id: "a4", account_name: "Old savings", asset_kind: :cash,
      original: Money.new(0, "USD"), converted: Money.new(0, "USD"), valued_on: @today,
      included_ratio: 1, zakatable: Money.new(0, "USD"), rule_id: :cash_full
    )
    result = Zakat::Result.new(status: :due, currency: "USD", as_of: @today, nisab: result.nisab,
                               line_items: result.line_items + [ shares, empty ])
    walkthrough = walkthrough(result)

    assert_equal [ "Checking" ], walkthrough.counted_items.map(&:account_name)
    assert_equal [ "Brokerage" ], walkthrough.uncounted_items.map(&:account_name)
    assert_equal 1, walkthrough.empty_item_count
    assert_equal [ :stocks_long_term_dividends ], step(walkthrough.steps, :excluded).rule_ids
    assert_not_includes step(walkthrough.steps, :counted).rule_ids, :stocks_long_term_dividends
  end

  test "accounts in other currencies add a first step with the rates used" do
    base = result(:due, assets: 10_000)
    shekels = Zakat::Result::LineItem.new(
      account_id: "a5", account_name: "Shekel savings", asset_kind: :cash,
      original: Money.new(4_000, "ILS"), converted: Money.new(1_000, "USD"), fx_rate: BigDecimal("0.25"),
      valued_on: @today, included_ratio: 1, zakatable: Money.new(1_000, "USD"), rule_id: :cash_full
    )
    result = Zakat::Result.new(status: :due, currency: "USD", as_of: @today, nisab: base.nisab,
                               line_items: base.line_items + [ shekels ])
    step = walkthrough(result).steps.first

    assert_equal({ "ILS" => BigDecimal("0.25") }, result.fx_rates)
    assert_equal :converted, step.key
    assert_equal({ currency: "USD", date: @today }, step.values)
    assert_equal [ :currencies_converted_on_zakat_date ], step.rule_ids
  end

  test "payments already made add a final step" do
    base = result(:due, assets: 10_000)
    paid = Zakat::Result.new(status: :due, currency: "USD", as_of: @today, nisab: base.nisab,
                             line_items: base.line_items, paid: Money.new(100, "USD"))
    step = walkthrough(paid).steps.last

    assert_equal :paid, step.key
    assert_equal Money.new(150, "USD"), step.values[:remaining]
    assert_equal %i[payments_credited early_payment_allowed], step.rule_ids
  end

  private
    def walkthrough(result, debt_mode: "due_now")
      Zakat::Walkthrough.new(result, debt_mode: debt_mode)
    end

    def step(steps, key)
      steps.find { |s| s.key == key }
    end

    def result(status, assets:, debts: 0, exclusions: 0, nisab: true)
      Zakat::Result.new(
        status: status, currency: "USD", as_of: @today,
        nisab: nisab ? Zakat::Result::Nisab.new(standard: :gold, grams: 85, price_per_gram: Money.new(100, "USD"),
                                               price_currency: "USD", price_date: @today, value: Money.new(8_500, "USD"),
                                               rule_id: :nisab_gold_85g) : nil,
        line_items: [ Zakat::Result::LineItem.new(
          account_id: "a1", account_name: "Checking", asset_kind: :cash,
          original: Money.new(assets, "USD"), converted: Money.new(assets, "USD"), valued_on: @today,
          included_ratio: 1, zakatable: Money.new(assets, "USD"), rule_id: :cash_full
        ) ],
        deductions: debts.zero? ? [] : [ Zakat::Result::Deduction.new(
          account_id: "a2", account_name: "Card", original: Money.new(debts, "USD"), converted: Money.new(debts, "USD"),
          valued_on: @today, deducted: Money.new(debts, "USD"), rule_id: :debt_due_now
        ) ],
        exclusions: Array.new(exclusions) { |i|
          Zakat::Result::Exclusion.new(account_id: "x#{i}", account_name: "Home", reason: :exempt_personal_use, rule_id: :personal_use_exempt)
        }
      )
    end
end
