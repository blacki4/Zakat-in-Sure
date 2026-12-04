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
    account = @family.accounts.create!(name: "Savings", balance: 20_000, currency: "USD", accountable: Depository.new, owner: @user)
    account.balances.create!(date: @today - 1200, balance: 20_000, currency: "USD", start_cash_balance: 20_000)
  end

  test "works out each past lunar year without a Zakat date, oldest first" do
    years = history.years

    assert_equal [ @today - 3 * 354, @today - 2 * 354, @today - 354 ], years.map(&:zakat_date)
    assert years.all? { |year| year.due == Money.new(500, "USD") }
    assert_equal Money.new(1_500, "USD"), history.total_owed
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
    assert_equal Money.new(1_000, "USD"), history.total_owed
    assert_equal Money.new(0, "USD"),
                 Zakat::Calculator.new(family: @family, user: @user, as_of: @today).call.paid
  end

  private
    def history
      Zakat::History.new(family: @family, user: @user, as_of: @today, years: 3)
    end
end
