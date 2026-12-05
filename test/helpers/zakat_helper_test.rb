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

  test "the conversion step names the currency and lists each exchange rate" do
    base = result(:due, assets: 10_000)
    shekels = Zakat::Result::LineItem.new(
      account_id: "a2", account_name: "Shekel savings", asset_kind: :cash,
      original: Money.new(4_000, "ILS"), converted: Money.new(1_000, "USD"), fx_rate: BigDecimal("0.25"),
      valued_on: @today, included_ratio: 1, zakatable: Money.new(1_000, "USD"), rule_id: :cash_full
    )
    result = Zakat::Result.new(status: :due, currency: "USD", as_of: @today, nisab: base.nisab,
                               line_items: base.line_items + [ shekels ])
    walkthrough = Zakat::Walkthrough.new(result, debt_mode: "due_now")
    converted = walkthrough.steps.first

    assert_equal [ [ "Israeli shekel (ILS)", nil, "1 ILS = 0.25 USD" ] ], zakat_step_rows(converted, walkthrough, result)
    assert_includes zakat_step_text(converted), "US dollar (USD)"
    assert_equal I18n.t("zakat.walkthrough.show_rates", count: 1), zakat_step_rows_title(converted, 1)
  end

  test "money in a currency written in Arabic shows its code on English pages" do
    riyals = Money.new(1_000, "SAR")

    assert_equal format_money(riyals, unit: "SAR", format: "%u %n"), zakat_money(riyals)
    assert_no_match(/\p{Arabic}/, zakat_money(riyals))
    I18n.with_locale(:ar) { assert_equal format_money(riyals), zakat_money(riyals) }
    assert_equal format_money(Money.new(5, "USD")), zakat_money(Money.new(5, "USD"))
  end

  test "metal weights read as grams and karat" do
    assert_equal "250.5 g of 21 karat gold", zakat_metal_weight(BigDecimal("250.5"), 21, :gold)
    assert_equal "1,000 g of silver", zakat_metal_weight(BigDecimal("1000"), nil, :silver)
  end

  test "Arabic pages read right to left" do
    I18n.with_locale(:ar) { assert_equal "rtl", zakat_dir }
    I18n.with_locale(:en) { assert_equal "ltr", zakat_dir }
  end

  test "the language switch offers the other Zakat languages" do
    I18n.with_locale(:en) { assert_equal [ "ar" ], zakat_other_locales }
    I18n.with_locale(:ar) { assert_equal [ "en" ], zakat_other_locales }
  end

  test "currencies are named in the page language, with their code" do
    assert_equal "Jordanian dinar (JOD)", zakat_currency_label("JOD")
    I18n.with_locale(:ar) { assert_equal "دينار أردني (JOD)", zakat_currency_label("JOD") }
    assert_equal "#{Money::Currency.new("CHF").name} (CHF)", zakat_currency_label("CHF")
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
