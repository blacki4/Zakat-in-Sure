require "test_helper"

class ZakatDemoTest < ActiveSupport::TestCase
  USD_ILS = BigDecimal("3.7")

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("zakat:demo")
    Rake::Task["zakat:demo"].reenable

    provider = mock("fx provider")
    provider.stubs(:fetch_exchange_rates).returns(Provider::Response.new(success?: false, data: nil, error: Provider::Error.new("unsupported currency")))
    provider.stubs(:fetch_exchange_rates).with { |args| args[:from] == "USD" && args[:to] == "ILS" }.returns(usd_ils_response)
    ExchangeRate.stubs(:provider).returns(provider)

    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "ILS", date: Date.current, per_gram: BigDecimal("300"), source: "test")
    )
  end

  test "builds a family whose Zakat is due, with every kind of account the demo shows" do
    out, = capture_io { Rake::Task["zakat:demo"].invoke }

    user = User.find_by!(email: ZakatDemo::DEFAULT_EMAIL)
    assert_match user.email, out
    assert_equal "ILS", user.family.currency

    result = Zakat::Calculator.new(family: user.family, user: user, as_of: Date.current).call

    assert_equal :due, result.status
    assert_empty result.warnings

    savings = result.line_items.find { |item| item.account_name == "Arab Bank Savings (JOD)" }
    assert_equal "JOD", savings.original.currency.iso_code
    assert_in_delta USD_ILS * ZakatDemo::USD_PER_JOD, savings.fx_rate, 0.001

    assert result.line_items.any? { |item| item.account_name == "Gold Bars" && item.rule_id == :gold_stored_market_value }
    assert_equal :exempt_jewelry, exclusion_for(result, "Wedding Jewelry").reason
    assert_equal 100, result.line_items.find { |item| item.account_name == "Gold Coins (24k)" }.quantity_grams
    assert result.line_items.any? { |item| item.account_name == "Silver Savings" && item.rule_id == :silver_stored_market_value }
    assert_equal :exempt_jewelry, exclusion_for(result, "Gold Bracelets (21k)").reason
    assert_equal :exempt_personal_use, exclusion_for(result, "Family Home").reason
    assert_equal :deferred_debt, exclusion_for(result, "Car Loan").reason
    assert_equal [ "Visa Card" ], result.deductions.map(&:account_name)

    assert_equal Money.new(1_000, "ILS"), result.paid
    assert ZakatSetting.for(user).zakat_date_set?
  end

  test "builds balance history from valuations through the account sync" do
    capture_io { Rake::Task["zakat:demo"].invoke }

    family = User.find_by!(email: ZakatDemo::DEFAULT_EMAIL).family
    checking = family.accounts.find_by!(name: "Bank of Palestine Checking")

    assert checking.balances.where(date: ..Date.current.prev_month(14)).exists?, "expected at least 14 months of balances"
    assert_equal 21_500, checking.balance
    coins = family.accounts.find_by!(name: "Gold Coins (24k)")
    assert coins.balances.where(date: ..Date.current.prev_month(35)).exists?, "expected three years of gold history"
    assert family.accounts.all? { |account| account.entries.valuations.exists? }
  end

  test "running it twice updates the same records" do
    capture_io { Rake::Task["zakat:demo"].invoke }
    family = User.find_by!(email: ZakatDemo::DEFAULT_EMAIL).family
    counts = -> { [ family.accounts.count, Entry.where(account: family.accounts).count, family.zakat_payments.count, family.users.count ] }
    before = counts.call

    Rake::Task["zakat:demo"].reenable
    capture_io { Rake::Task["zakat:demo"].invoke }

    assert_equal before, counts.call
  end

  private
    def exclusion_for(result, name)
      result.exclusions.find { |exclusion| exclusion.account_name == name } || flunk("no exclusion for #{name}")
    end

    def usd_ils_response
      start = Date.current.prev_month(ZakatDemo::HISTORY_MONTHS + 1)
      rates = (start..Date.current).map { |date| Provider::ExchangeRateConcept::Rate.new(date: date, from: "USD", to: "ILS", rate: USD_ILS) }
      Provider::Response.new(success?: true, data: rates, error: nil)
    end
end
