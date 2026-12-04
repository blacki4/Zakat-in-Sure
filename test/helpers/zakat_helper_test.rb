require "test_helper"

class ZakatHelperTest < ActionView::TestCase
  include ApplicationHelper

  setup do
    @today = Date.new(2026, 12, 4)
  end

  test "summary states the rate and the net wealth when Zakat is due" do
    result = result(:due, assets: 10_000)

    assert_equal I18n.t("zakat.show.summary.due", rate: "2.5%", net: format_money(Money.new(10_000, "USD"))),
                 zakat_summary(result)
  end

  test "summary compares with the nisab below it" do
    result = result(:below_nisab, assets: 100)

    assert_includes zakat_summary(result), format_money(Money.new(8_500, "USD"))
  end

  test "step text formats money, dates and the metal for the outcome" do
    steps = Zakat::Walkthrough.new(result(:due, assets: 10_000), debt_mode: "due_now").steps
    nisab = steps.find { |step| step.key == :nisab }
    hawl = steps.find { |step| step.key == :hawl }

    assert_includes zakat_step_text(nisab), format_money(Money.new(8_500, "USD"))
    assert_includes zakat_step_text(nisab), I18n.t("zakat.show.metals.gold")
    assert_includes zakat_step_text(hawl), I18n.l(@today - 354, format: :long)
  end

  test "step rows list each step's accounts" do
    result = result(:due, assets: 10_000)
    walkthrough = Zakat::Walkthrough.new(result, debt_mode: "due_now")
    counted = walkthrough.steps.find { |step| step.key == :counted }

    assert_equal [ [ "Checking", I18n.t("zakat.rules.cash_full.name"), format_money(Money.new(10_000, "USD")) ] ],
                 zakat_step_rows(counted, walkthrough, result)
  end

  private
    def result(status, assets:)
      Zakat::Result.new(
        status: status, currency: "USD", as_of: @today,
        nisab: Zakat::Result::Nisab.new(standard: :gold, grams: 85, price_per_gram: Money.new(100, "USD"),
                                         price_currency: "USD", price_date: @today, value: Money.new(8_500, "USD"),
                                         rule_id: :nisab_gold_85g),
        line_items: [ Zakat::Result::LineItem.new(
          account_id: "a1", account_name: "Checking", asset_kind: :cash,
          original: Money.new(assets, "USD"), converted: Money.new(assets, "USD"), valued_on: @today,
          included_ratio: 1, zakatable: Money.new(assets, "USD"), rule_id: :cash_full
        ) ]
      )
    end
end
