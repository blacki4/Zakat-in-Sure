require "test_helper"

class Zakat::InputsTest < ActiveSupport::TestCase
  setup do
    @family = families(:empty)
    @family.update!(currency: "USD")
    @user = users(:empty)
    @today = Date.current
    Zakat::MetalPrice.stubs(:prefetch)
    # Gold at 100 USD per gram: the nisab is 8,500 USD.
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: @today, per_gram: BigDecimal(100), source: "test")
    )
    @account = @family.accounts.create!(name: "Savings", balance: 20_000, currency: "USD", accountable: Depository.new, owner: @user)
    @account.balances.create!(date: @today - 1500, balance: 20_000, currency: "USD", start_cash_balance: 20_000)
  end

  test "preloaded balances are the latest row on or before each date, in the account's currency" do
    @account.balances.create!(date: @today - 100, balance: 15_000, currency: "USD", start_cash_balance: 15_000)
    @account.balances.create!(date: @today - 50, balance: 99_999, currency: "EUR", start_cash_balance: 99_999)
    inputs = Zakat::Inputs.new(family: @family, user: @user)

    inputs.preload_balances([ @today - 2000, @today - 200, @today - 10 ])

    assert_nil inputs.balances_on(@today - 2000)[@account.id]
    assert_equal 20_000, inputs.balances_on(@today - 200)[@account.id][:total]
    assert_equal({ total: 15_000, cash: 15_000, date: @today - 100 }, inputs.balances_on(@today - 10)[@account.id])
  end

  test "today falls back to the account's own balance when no row exists yet" do
    other = @family.accounts.create!(name: "New", balance: 700, currency: "USD", accountable: Depository.new, owner: @user)

    assert_equal 700, Zakat::Inputs.new(family: @family, user: @user).balances_on(@today)[other.id][:total]
  end

  test "history reads balances in the same number of queries however many years it covers" do
    assert_equal balance_queries { history(years: 3).current }, balance_queries { history(years: 10).current }
  end

  test "a new balance changes the result straight away, past years included" do
    before = history(years: 3)
    assert_equal 500, before.years.first.due.amount

    @account.balances.create!(date: @today - 3 * 354 - 1, balance: 40_000, currency: "USD", start_cash_balance: 40_000)

    assert_equal 1_000, history(years: 3).years.first.due.amount
  end

  test "a new payment changes what is owed straight away" do
    owed = history(years: 3).total_owed

    ZakatPayment.create!(family: @family, user: @user, amount: 100, currency: "USD", paid_on: @today,
                         applies_on: @today - 354, recipient_kind: "person", payment_method: "cash")

    assert_equal owed - Money.new(100, "USD"), history(years: 3).total_owed
  end

  private
    def history(years:)
      Zakat::History.new(family: @family, user: @user, as_of: @today, years: years)
    end

    def balance_queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 if payload[:sql].match?(/FROM\s+"?balances"?/i) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
end
