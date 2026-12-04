require "test_helper"

class ZakatPaymentTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @family = @user.family
  end

  test "valid with an amount, a date, a recipient kind and a method" do
    assert payment.valid?
  end

  test "rejects a future date, a non-positive amount and unknown options" do
    assert_not payment(paid_on: Date.current + 1).valid?
    assert_not payment(amount: 0).valid?
    assert_not payment(recipient_kind: "stranger").valid?
    assert_not payment(payment_method: "crypto").valid?
  end

  test "the account must be in the family and in the payment currency" do
    assert_not payment(account: accounts(:depository), currency: "EUR").valid?
    assert payment(account: accounts(:depository), currency: accounts(:depository).currency).valid?

    other_family = payment(family: families(:empty))
    assert_not other_family.valid?
  end

  test "credited_on covers the lunar year ending on the date" do
    date = Date.new(2026, 12, 4)
    inside = payment(paid_on: date - 353).tap(&:save!)
    payment(paid_on: date - 354).save!

    assert_equal [ inside ], ZakatPayment.credited_on(date).to_a
  end

  test "recording a transaction adds an outflow to the account and deleting removes it" do
    account = accounts(:depository)
    record = payment(account: account, currency: account.currency, recipient_name: "Zakat committee").tap(&:save!)

    assert_difference -> { account.entries.count }, 1 do
      record.record_transaction!
    end
    assert_equal 250, record.entry.amount
    assert_includes record.entry.name, "Zakat committee"

    assert_difference -> { account.entries.count }, -1 do
      record.destroy_with_entry!
    end
  end

  private
    def payment(**attrs)
      ZakatPayment.new({
        family: @family, user: @user, amount: 250, currency: "USD", paid_on: Date.current,
        recipient_kind: "organization", payment_method: "bank_transfer"
      }.merge(attrs))
    end
end
