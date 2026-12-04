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
