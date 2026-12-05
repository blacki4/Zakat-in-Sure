require "test_helper"

class ZakatPaymentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  test "shows the three questions and a nearby-organizations map link" do
    get new_zakat_payment_url

    assert_response :success
    assert_select "input[type=radio][name='zakat_payment[recipient_kind]']", count: ZakatPayment::RECIPIENT_KINDS.size
    assert_select "input[type=radio][name='zakat_payment[payment_method]']", count: ZakatPayment::PAYMENT_METHODS.size
    assert_select "a[href^='https://www.google.com/maps/search/'][target=_blank]"
  end

  test "saves a payment in the family currency and credits it" do
    assert_difference -> { ZakatPayment.where(user: @user).count }, 1 do
      post zakat_payments_url, params: { zakat_payment: payment_params }
    end

    assert_redirected_to zakat_url
    payment = ZakatPayment.where(user: @user).last
    assert_equal @user.family.currency, payment.currency
    assert_equal "Local committee", payment.recipient_name
  end

  test "records the payment as a transaction on a chosen account" do
    account = accounts(:depository)

    assert_difference -> { account.entries.count }, 1 do
      post zakat_payments_url, params: { zakat_payment: payment_params(account_id: account.id, record_transaction: "1") }
    end
    assert_equal account, ZakatPayment.where(user: @user).last.account
  end

  test "keeps the payment and explains when its transaction can't be added" do
    ZakatPayment.any_instance.stubs(:record_transaction!).raises(ActiveRecord::RecordInvalid)

    assert_difference -> { ZakatPayment.where(user: @user).count }, 1 do
      post zakat_payments_url, params: { zakat_payment: payment_params(account_id: accounts(:depository).id, record_transaction: "1") }
    end

    assert_redirected_to zakat_url
    assert_equal I18n.t("zakat_payments.create.transaction_failed", account: accounts(:depository).name), flash[:alert]
  end

  test "ignores an account the user cannot write to" do
    sign_in users(:family_member)
    other_users_account = @user.family.accounts.create!(name: "Admin savings", balance: 100, currency: "USD",
                                                       accountable: Depository.new, owner: @user)

    post zakat_payments_url, params: { zakat_payment: payment_params(account_id: other_users_account.id, record_transaction: "1") }

    assert_nil ZakatPayment.where(user: users(:family_member)).last.account
    assert_equal 0, other_users_account.entries.count
  end

  test "paying a past year's Zakat records it against that year's Zakat date" do
    past = Date.current - 354

    get new_zakat_payment_url(for: past.iso8601)
    assert_response :success
    assert_select "input[type=hidden][name='zakat_payment[applies_on]'][value=?]", past.iso8601

    post zakat_payments_url, params: { zakat_payment: payment_params(applies_on: past.iso8601) }

    payment = ZakatPayment.where(user: @user).last
    assert_equal past, payment.applies_on
    assert_equal Date.current, payment.paid_on
  end

  test "rejects a future date" do
    post zakat_payments_url, params: { zakat_payment: payment_params(paid_on: Date.current + 3) }

    assert_response :unprocessable_entity
  end

  test "deletes only the user's own payments" do
    own = ZakatPayment.create!(family: @user.family, user: @user, amount: 10, currency: "USD", paid_on: Date.current,
                               recipient_kind: "person", payment_method: "cash")
    others = ZakatPayment.create!(family: @user.family, user: users(:family_member), amount: 10, currency: "USD",
                                  paid_on: Date.current, recipient_kind: "person", payment_method: "cash")

    delete zakat_payment_url(own)
    assert_redirected_to zakat_url
    assert_not ZakatPayment.exists?(own.id)

    delete zakat_payment_url(others)
    assert_response :not_found
    assert ZakatPayment.exists?(others.id)
  end

  test "a payment is recorded in the currency the Zakat is shown in" do
    ZakatSetting.create!(family: @user.family, user: @user, currency: "EUR")
    ExchangeRate.stubs(:find_or_fetch_rate).returns(OpenStruct.new(rate: BigDecimal("0.9")))

    get new_zakat_payment_url
    assert_select "label", text: I18n.t("zakat_payments.new.details.amount", currency: "EUR")

    post zakat_payments_url, params: { zakat_payment: payment_params }

    assert_redirected_to zakat_url
    assert_equal "EUR", ZakatPayment.where(user: @user).last.currency
  end

  test "with a past year still unpaid, paying starts with the oldest one" do
    oldest = Date.current - 2 * Zakat::Calculator::LUNAR_YEAR_DAYS
    year = Zakat::History::Year.new(zakat_date: oldest, hijri_year: 1446,
                                    result: Zakat::Result.new(status: :due, currency: @user.family.currency, as_of: oldest))
    Zakat::History.any_instance.stubs(:years).returns([ year ])
    Zakat::Result.any_instance.stubs(:remaining_due).returns(Money.new(40, @user.family.currency))

    get new_zakat_payment_url

    assert_select "input[name='zakat_payment[applies_on]'][value=?]", oldest.iso8601
    assert_select "input[name='zakat_payment[amount]'][value=?]", "40.0"
  end

  private
    def payment_params(**overrides)
      { amount: "250", paid_on: Date.current.to_s, recipient_kind: "organization",
        recipient_name: "Local committee", payment_method: "bank_transfer" }.merge(overrides)
    end
end
