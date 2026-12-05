require "test_helper"

class Zakat::CalculatorTest < ActiveSupport::TestCase
  setup do
    @family = families(:empty)
    @family.update!(currency: "USD")
    @user = users(:empty)
    @today = Date.new(2026, 12, 4)
    @year_ago = @today - Zakat::Calculator::LUNAR_YEAR_DAYS

    # Gold at 100 USD per pure gram: the 24k gold nisab is 85 × 100 = 8,500 USD.
    stub_metal_price(100)
    Zakat::MetalPrice.stubs(:prefetch)
  end

  # ----- Status and amount -----

  test "cash above the nisab for a full lunar year is due at 2.5%" do
    cash_account(10_000, since: @year_ago - 30)

    result = calculate

    assert_equal :due, result.status
    assert_equal Money.new(10_000, "USD"), result.net_zakatable
    assert_equal Money.new(250, "USD"), result.amount_due
    assert_equal [ :cash_full ], result.line_items.map(&:rule_id)
    assert_equal :nisab_gold_85g, result.nisab.rule_id
    assert_equal Money.new(8_500, "USD"), result.nisab.value
  end

  test "an old gold price still gives a nisab, with a warning naming its date" do
    cash_account(10_000, since: @year_ago - 30)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: @today - 9, per_gram: BigDecimal("100"), source: "test", stale: true)
    )

    result = calculate

    assert result.nisab.stale
    assert_equal @today - 9, result.nisab.price_date
    assert_includes result.warnings.map(&:code), :stale_metal_price
  end

  test "below the nisab nothing is due and the gap is reported" do
    cash_account(8_000, since: @year_ago - 30)

    result = calculate

    assert_equal :below_nisab, result.status
    assert_equal Money.new(0, "USD"), result.amount_due
    assert_equal Money.new(500, "USD"), result.remaining_to_nisab
  end

  test "hawl is incomplete when wealth had not reached the nisab a lunar year ago" do
    account = cash_account(1_000, since: @year_ago - 30)
    set_balance(account, @today - 10, 20_000)

    assert_equal :hawl_incomplete, calculate.status
  end

  test "editing an old balance changes the result" do
    account = cash_account(20_000, since: @today - 10)
    assert_equal :hawl_incomplete, calculate.status

    set_balance(account, @year_ago - 5, 20_000)

    assert_equal :due, calculate.status
  end

  test "silver standard uses 595 grams of pure silver" do
    ZakatSetting.create!(family: @family, user: @user, nisab_standard: "silver")
    Zakat::MetalPrice.stubs(:per_gram).returns(quote(:silver, 1))
    cash_account(1_000, since: @year_ago - 30)

    result = calculate

    assert_equal :due, result.status
    assert_equal :nisab_silver_595g, result.nisab.rule_id
    assert_equal Money.new(595, "USD"), result.nisab.value
  end

  test "gold karat setting lowers the nisab price" do
    ZakatSetting.create!(family: @family, user: @user, nisab_gold_karat: 21)

    assert_equal Money.new(BigDecimal("7437.5"), "USD"), calculate.nisab.value
  end

  test "manual nisab amount is converted to the family currency" do
    ZakatSetting.create!(family: @family, user: @user, nisab_source: "manual_amount",
                         manual_nisab_amount: 32_000, manual_nisab_currency: "ILS")
    stub_rate(0.25)

    result = calculate

    assert_equal :manual, result.nisab.standard
    assert_equal Money.new(8_000, "USD"), result.nisab.value
  end

  test "an announced nisab is converted, and the lunar-year check uses last year's announcement" do
    ZakatSetting.create!(family: @family, user: @user, nisab_choice: "announced:fatwa_council_48")
    stub_rate(0.25) # ILS to USD
    account = cash_account(7_000, since: @year_ago - 30)
    set_balance(account, @today - 10, 9_000)

    result = calculate

    # 32,000 ILS now (8,000 USD); 26,000 ILS a lunar year ago (6,500 USD).
    assert_equal :announced, result.nisab.standard
    assert_equal :nisab_announced, result.nisab.rule_id
    assert_equal Money.new(8_000, "USD"), result.nisab.value
    assert_equal 1447, result.nisab.announcement.hijri_year
    assert_equal :due, result.status
  end

  test "needs input when no metal price is available" do
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)
    cash_account(50_000, since: @year_ago - 30)

    result = calculate

    assert_equal :needs_input, result.status
    assert_equal [ :no_metal_price ], result.warnings.map(&:code)
  end

  # ----- Categories -----

  test "personal-use property is excluded with its rule" do
    create_account(Property.new, 300_000, since: @year_ago - 30)

    result = calculate

    assert_empty result.line_items
    assert_equal [ :personal_use_exempt ], result.exclusions.map(&:rule_id)
  end

  test "property marked as trade goods is counted" do
    property = create_account(Property.new, 300_000, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: property, category: "trade_goods")

    assert_equal [ :trade_goods_market_value ], calculate.line_items.map(&:rule_id)
  end

  test "jewelry gold is exempt, stored gold is counted" do
    jewelry = create_account(OtherAsset.new, 9_000, since: @year_ago - 30)
    stored = create_account(OtherAsset.new, 9_000, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: jewelry, category: "gold_jewelry")
    ZakatAccountRule.create!(family: @family, account: stored, category: "gold_stored")

    result = calculate

    assert_equal [ :gold_stored_market_value ], result.line_items.map(&:rule_id)
    assert_equal [ :jewelry_exempt ], result.exclusions.map(&:rule_id)
  end

  test "due debts are deducted, deferred loans are not" do
    cash_account(20_000, since: @year_ago - 30)
    create_account(CreditCard.new, 2_000, since: @year_ago - 30)
    create_account(Loan.new, 50_000, since: @year_ago - 30)

    result = calculate

    assert_equal [ :debt_due_now ], result.deductions.map(&:rule_id)
    assert_equal Money.new(18_000, "USD"), result.net_zakatable
    assert_includes result.exclusions.map(&:rule_id), :deferred_debt_not_deducted
  end

  test "an overpaid credit card is not deducted" do
    cash_account(20_000, since: @year_ago - 30)
    create_account(CreditCard.new, -500, since: @year_ago - 30)

    result = calculate

    assert_empty result.deductions
    assert_equal Money.new(20_000, "USD"), result.net_zakatable
  end

  test "an overdrawn cash account is deducted as a debt due now" do
    cash_account(20_000, since: @year_ago - 30)
    cash_account(-1_000, since: @year_ago - 30)

    result = calculate

    assert_equal [ :debt_due_now ], result.deductions.map(&:rule_id)
    assert_equal Money.new(1_000, "USD"), result.total_deductions
    assert_equal Money.new(19_000, "USD"), result.net_zakatable
  end

  test "payments made this lunar year, early ones included, are taken off what is due" do
    cash_account(20_000, since: @year_ago - 30)
    pay(100, on: @today - 300) # early: before the Zakat date, inside the year
    pay(50, on: @today - 10)
    pay(999, on: @today - 400) # last year's Zakat, not credited

    result = calculate

    assert_equal Money.new(500, "USD"), result.amount_due
    assert_equal Money.new(150, "USD"), result.paid
    assert_equal Money.new(350, "USD"), result.remaining_due
    assert_not result.fully_paid?
  end

  test "paying everything marks the Zakat as fully paid" do
    cash_account(20_000, since: @year_ago - 30)
    pay(500, on: @today - 1)

    assert calculate.fully_paid?
  end

  test "an early estimate is offered once the nisab is reached, even before the lunar year completes" do
    account = cash_account(1_000, since: @year_ago - 30)
    set_balance(account, @today - 10, 20_000)

    result = calculate

    assert_equal :hawl_incomplete, result.status
    assert_equal Money.new(0, "USD"), result.amount_due
    assert_equal Money.new(500, "USD"), result.estimated_due
  end

  test "no early estimate below the nisab" do
    cash_account(1_000, since: @year_ago - 30)

    assert_nil calculate.estimated_due
  end

  test "debt mode none deducts nothing" do
    ZakatSetting.create!(family: @family, user: @user, debt_mode: "none")
    cash_account(20_000, since: @year_ago - 30)
    create_account(CreditCard.new, 2_000, since: @year_ago - 30)

    result = calculate

    assert_empty result.deductions
    assert_equal Money.new(20_000, "USD"), result.net_zakatable
  end

  test "long-term investments count their cash; shares only in full-value mode" do
    create_account(Investment.new, 30_000, cash: 4_000, since: @year_ago - 30)

    result = calculate
    shares = result.line_items.find { |i| i.asset_kind == :stocks_long_term }

    assert_equal Money.new(4_000, "USD"), result.total_assets
    assert_equal :stocks_long_term_dividends, shares.rule_id
    assert_equal 0, shares.included_ratio

    ZakatSetting.create!(family: @family, user: @user, long_term_stocks_mode: "full_value")

    assert_equal Money.new(30_000, "USD"), calculate.total_assets
  end

  test "crypto is counted at its balance" do
    create_account(Crypto.new, 12_000, since: @year_ago - 30)

    assert_equal [ :crypto_market_value ], calculate.line_items.map(&:rule_id)
  end

  # ----- Gold and silver by weight -----

  test "gold entered by weight counts at the day's price for its weight and karat" do
    account = create_account(Investment.new(subtype: "gold"), 1, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: account, category: "gold_stored", gold_karat: 21, metal_grams: 100)

    result = calculate
    item = result.line_items.first

    # 100 g × 21/24 × 100 USD a gram of pure gold.
    assert_equal Money.new(8_750, "USD"), item.zakatable
    assert_equal BigDecimal(100), item.quantity_grams
    assert_equal 21, item.karat
    assert_equal :due, result.status
  end

  test "metal acquired less than a lunar year ago does not complete the hawl" do
    account = create_account(Investment.new(subtype: "gold"), 1, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: account, category: "gold_stored", metal_grams: 100,
                             metal_owned_since: @today - 100)

    assert_equal :hawl_incomplete, calculate.status
  end

  test "jewelry entered by weight stays exempt" do
    account = create_account(OtherAsset.new, 1, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: account, category: "gold_jewelry", metal_grams: 200)

    result = calculate

    assert_empty result.line_items
    assert_equal [ :exempt_jewelry ], result.exclusions.map(&:reason)
  end

  test "metal by weight without a price is left out with a warning" do
    ZakatSetting.create!(family: @family, user: @user, nisab_source: "manual_amount",
                         manual_nisab_amount: 1_000, manual_nisab_currency: "USD")
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)
    account = create_account(Investment.new(subtype: "gold"), 1, since: @year_ago - 30)
    ZakatAccountRule.create!(family: @family, account: account, category: "gold_stored", metal_grams: 100)

    result = calculate

    assert_equal [ :no_metal_price ], result.exclusions.map(&:reason)
    assert_equal [ :no_metal_price ], result.warnings.map(&:code)
  end

  # ----- Currencies -----

  test "foreign accounts are converted at the Zakat date rate and keep the original" do
    stub_rate(0.25)
    cash_account(40_000, currency: "ILS", since: @year_ago - 30)

    item = calculate.line_items.first

    assert_equal Money.new(40_000, "ILS"), item.original
    assert_equal Money.new(10_000, "USD"), item.converted
    assert_equal BigDecimal("0.25"), item.fx_rate
  end

  test "the Zakat is worked out in the currency the user chose" do
    ZakatSetting.create!(family: @family, user: @user, currency: "EUR")
    stub_rate(0.5)
    cash_account(20_000, since: @year_ago - 30)
    pay(100, on: @today)

    result = calculate

    assert_equal "EUR", result.currency
    assert_equal :due, result.status
    assert_equal Money.new(10_000, "EUR"), result.net_zakatable
    assert_equal Money.new(250, "EUR"), result.amount_due
    assert_equal Money.new(50, "EUR"), result.paid
    assert_equal({ "USD" => BigDecimal("0.5") }, result.fx_rates)
  end

  test "an account with no exchange rate is excluded with a warning, not counted as zero" do
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)
    cash_account(40_000, currency: "JOD", since: @year_ago - 30)

    result = calculate

    assert_empty result.line_items
    assert_equal [ :missing_exchange_rate ], result.exclusions.map(&:rule_id)
    assert_equal [ :no_exchange_rate ], result.warnings.map(&:code)
  end

  # ----- Access -----

  test "only accounts the user can access are counted" do
    mine = cash_account(10_000, since: @year_ago - 30)
    theirs = cash_account(50_000, since: @year_ago - 30, owner: users(:josh))
    theirs.account_shares.destroy_all
    other_family = accounts(:depository)

    ids = calculate.line_items.map(&:account_id)

    assert_includes ids, mine.id
    assert_not_includes ids, theirs.id
    assert_not_includes ids, other_family.id
  end

  test "an account shared into the user's finances is counted" do
    theirs = cash_account(50_000, since: @year_ago - 30, owner: users(:josh))
    theirs.share_with!(@user, include_in_finances: true)

    assert_includes calculate.line_items.map(&:account_id), theirs.id
  end

  # ----- Monthly breakdown -----

  test "monthly breakdown estimates each month end" do
    account = cash_account(5_000, since: @today - 200)
    set_balance(account, Date.new(2026, 10, 15), 20_000)

    months = Zakat::Calculator.new(family: @family, user: @user, as_of: @today).monthly_breakdown(months: 3)

    assert_equal [ Date.new(2026, 9, 30), Date.new(2026, 10, 31), Date.new(2026, 11, 30) ], months.map(&:month_end)
    assert_equal %i[below_nisab due due], months.map(&:status)
    assert_equal Money.new(500, "USD"), months.last.estimated_zakat
  end

  private
    def calculate
      Zakat::Calculator.new(family: @family, user: @user, as_of: @today).call
    end

    def cash_account(amount, since:, currency: "USD", owner: @user)
      create_account(Depository.new, amount, since: since, currency: currency, owner: owner)
    end

    def create_account(accountable, amount, since:, cash: nil, currency: "USD", owner: @user)
      account = @family.accounts.create!(
        name: "#{accountable.class.name} #{SecureRandom.hex(2)}", balance: amount,
        cash_balance: cash || amount, currency: currency, accountable: accountable, owner: owner
      )
      set_balance(account, since, amount, cash: cash)
      account.reload
    end

    def set_balance(account, date, amount, cash: nil)
      cash ||= amount
      row = account.balances.find_or_initialize_by(date: date, currency: account.currency)
      row.update!(balance: amount, start_cash_balance: cash, start_non_cash_balance: amount - cash)
    end

    def pay(amount, on:)
      ZakatPayment.create!(family: @family, user: @user, amount: amount, currency: "USD", paid_on: on,
                           recipient_kind: "person", payment_method: "cash")
    end

    def stub_metal_price(per_gram)
      Zakat::MetalPrice.stubs(:per_gram).returns(quote(:gold, per_gram))
    end

    def quote(metal, per_gram)
      Zakat::MetalPrice::Quote.new(metal: metal, currency: "USD", date: @today, per_gram: BigDecimal(per_gram.to_s), source: "test")
    end

    def stub_rate(rate)
      ExchangeRate.stubs(:find_or_fetch_rate).returns(OpenStruct.new(rate: BigDecimal(rate.to_s)))
    end
end
