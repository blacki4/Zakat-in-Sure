require "test_helper"

class Zakat::HistoryTest < ActiveSupport::TestCase
  setup do
    @family = families(:empty)
    @family.update!(currency: "USD")
    @user = users(:empty)
    @today = Date.new(2026, 12, 4)
    Zakat::MetalPrice.stubs(:prefetch)
    # Gold at 100 USD per gram: the nisab is 8,500 USD.
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: @today, per_gram: BigDecimal(100), source: "test")
    )
    @account = @family.accounts.create!(name: "Savings", balance: 20_000, currency: "USD", accountable: Depository.new, owner: @user)
    @account.balances.create!(date: @today - 1500, balance: 20_000, currency: "USD", start_cash_balance: 20_000)
  end

  test "works out each past lunar year without a Zakat date, oldest first" do
    years = history.years

    assert_equal [ @today - 3 * 354, @today - 2 * 354, @today - 354 ], years.map(&:zakat_date)
    # Each unpaid year is a debt taken off the next: 20,000, then 19,500,
    # then 19,012.50 are zakated.
    assert_equal [ 500, 487.5, 475.3125 ], years.map { |year| year.due.amount.to_f }
    assert_in_delta 1_462.8125, history.total_owed.amount, 0.0001
  end

  test "goes back over every year since the balance history begins" do
    @account.balances.create!(date: @today - 3_600, balance: 20_000, currency: "USD", start_cash_balance: 20_000)

    years = Zakat::History.new(family: @family, user: @user, as_of: @today).years

    assert_equal 10, years.size
    # The oldest year's lunar year starts before the first balance.
    assert_equal :hawl_incomplete, years.first.result.status
    due = years.drop(1)
    assert due.all? { |year| year.result.due? }
    assert due.each_cons(2).all? { |older, newer| newer.due < older.due }, "each year deducts the Zakat still owed before it"
  end

  test "with exactly the nisab, two unpaid years owe only one year's Zakat" do
    @account.balances.update_all(balance: 8_500, start_cash_balance: 8_500)
    @account.update!(balance: 8_500, cash_balance: 8_500)

    years = Zakat::History.new(family: @family, user: @user, as_of: @today, years: 2).years

    assert_equal [ :due, :below_nisab ], years.map { |year| year.result.status }
    assert_equal Money.new(212.5, "USD"), years.first.due
  end

  test "this year's Zakat takes off what past years still owe" do
    history = self.history
    current = history.current

    deduction = current.deductions.find { |d| d.rule_id == :past_zakat_deducted }
    assert_equal history.total_owed, deduction.deducted
    assert_equal Money.new(20_000, "USD") - history.total_owed, current.net_zakatable
  end

  test "past Zakat is not deducted when the user does not deduct debts" do
    ZakatSetting.create!(family: @family, user: @user, debt_mode: "none")

    assert_equal [ 500, 500, 500 ], history.years.map { |year| year.due.amount.to_i }
    assert_empty history.current.deductions
  end

  test "uses the yearly Hijri Zakat date when one is set" do
    ZakatSetting.create!(family: @family, user: @user, hijri_month: 9, hijri_day: 1)

    years = history.years

    assert years.all? { |year| Zakat::HijriDate.from_gregorian(year.zakat_date).then { |h| [ h.month, h.day ] } == [ 9, 1 ] }
    assert years.all? { |year| year.zakat_date < @today }
    assert_equal years.map(&:hijri_year).sort, years.map(&:hijri_year)
  end

  test "a payment made late for a past year is credited to that year only" do
    past = @today - 354
    ZakatPayment.create!(family: @family, user: @user, amount: 500, currency: "USD", paid_on: @today,
                         applies_on: past, recipient_kind: "person", payment_method: "cash")

    owed = history.years.to_h { |year| [ year.zakat_date, year.owed ] }

    assert_equal Money.new(0, "USD"), owed[past]
    assert_equal Money.new(987.5, "USD"), history.total_owed
    assert_equal Money.new(0, "USD"),
                 Zakat::Calculator.new(family: @family, user: @user, as_of: @today).call.paid
  end

  test "paying an old year late does not raise the years after it" do
    before = history.years.map(&:due)
    oldest = @today - 3 * 354
    ZakatPayment.create!(family: @family, user: @user, amount: 500, currency: "USD", paid_on: @today,
                         applies_on: oldest, recipient_kind: "person", payment_method: "cash")

    # On the later Zakat dates the oldest year was still unpaid, so they still
    # deduct it: 487.5 and 475.3125 as before, and only the 500 paid drops off.
    assert_equal before, history.years.map(&:due)
    assert_in_delta 962.8125, history.total_owed.amount, 0.0001
  end

  test "a past year paid before the next Zakat date is not deducted from it" do
    oldest = @today - 3 * 354
    ZakatPayment.create!(family: @family, user: @user, amount: 500, currency: "USD", paid_on: oldest + 10,
                         applies_on: oldest, recipient_kind: "person", payment_method: "cash")

    assert_equal [ 500, 500, 487.5 ], history.years.map { |year| year.due.amount.to_f }
  end

  test "can be worked out in a currency other than the chosen one" do
    ExchangeRate.stubs(:find_or_fetch_rate).returns(OpenStruct.new(rate: BigDecimal("0.5")))

    other = Zakat::History.new(family: @family, user: @user, as_of: @today, years: 3, currency: "EUR")

    assert_equal "EUR", other.current.currency
    assert_equal "EUR", other.total_owed.currency.iso_code
    assert_equal "USD", history.current.currency
  end

  private
    def history
      Zakat::History.new(family: @family, user: @user, as_of: @today, years: 3)
    end
end
