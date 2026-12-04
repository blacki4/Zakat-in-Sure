require "test_helper"

# End to end: a balance recorded through the normal valuation form for a
# past date flows through Sure's own sync into balances, and the Zakat page
# reflects it without any Zakat-specific hook.
class ZakatRecalculationTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @user = users(:family_admin)
    @family = @user.family
    sign_in @user
    ensure_tailwind_build

    # Gold at 100 USD per pure gram: the nisab is 85 × 100 = 8,500 USD.
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal(100), source: "test")
    )

    @account = @family.accounts.create!(
      name: "Zakat test savings", balance: 0, currency: "USD", accountable: Depository.new, owner: @user
    )
  end

  test "recording an old balance completes the hawl and makes Zakat due" do
    record_balance(20_000, on: Date.current - 30)

    assert_equal :hawl_incomplete, zakat.status

    # A balance from more than a lunar year ago, entered after the fact.
    record_balance(20_000, on: Date.current - 400)

    result = zakat
    assert_equal :due, result.status
    assert result.amount_due.positive?

    get zakat_path
    assert_response :success
    assert_includes response.body, result.amount_due.format
  end

  test "editing a recent balance changes the amount by 2.5% of the change" do
    record_balance(20_000, on: Date.current - 400)
    before = zakat.amount_due

    record_balance(40_000, on: Date.current - 5)

    assert_equal Money.new(500, "USD"), zakat.amount_due - before
  end

  test "deleting the old balance makes the lunar year incomplete again" do
    record_balance(20_000, on: Date.current - 30)
    record_balance(20_000, on: Date.current - 400)
    assert_equal :due, zakat.status

    old_entry = @account.entries.find_by!(date: Date.current - 400)
    perform_enqueued_jobs { delete valuation_path(old_entry) }

    assert_equal :hawl_incomplete, zakat.status
  end

  private
    def record_balance(amount, on:)
      perform_enqueued_jobs do
        post valuations_path, params: { entry: { account_id: @account.id, amount: amount, date: on } }
      end
      assert_response :redirect
    end

    def zakat
      Zakat::Calculator.new(family: @family, user: @user, as_of: Date.current).call
    end
end
