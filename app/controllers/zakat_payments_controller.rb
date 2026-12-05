# Recording Zakat the user has paid. Sure moves no money: the user pays by
# bank transfer, card or cash, then records it here, optionally adding it to
# the paying account's transactions. Payments are in the currency the Zakat
# page shows.
class ZakatPaymentsController < ApplicationController
  include ZakatLocale, ZakatErrorRecovery

  recover_from_zakat_errors only: :new
  before_action :set_result, only: %i[new create]

  def new
    @payment = payments.new(
      paid_on: Date.current, applies_on: year_paid_for || Date.current, amount: suggested_amount,
      currency: payment_currency, recipient_kind: "organization", payment_method: "bank_transfer"
    )
  end

  def create
    @payment = payments.new(payment_params.merge(currency: payment_currency))
    @payment.account = payable_accounts.find_by(id: params.dig(:zakat_payment, :account_id))

    if @payment.save
      record_transaction_or_warn if record_transaction?
      redirect_to zakat_path, notice: t(".success")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    payments.find(params[:id]).destroy_with_entry!
    redirect_to zakat_path, notice: t(".success")
  end

  private
    # The payment itself is saved either way; if the account's transaction
    # can't be added, say so instead of failing the whole request.
    def record_transaction_or_warn
      @payment.record_transaction!
    rescue StandardError => error
      Rails.logger.error("[Zakat] payment #{@payment.id} transaction failed: #{error.class}: #{error.message}")
      Sentry.capture_exception(error) if defined?(Sentry)
      flash[:alert] = t(".transaction_failed", account: @payment.account.name)
    end

    def payments
      Current.family.zakat_payments.for_user(Current.user)
    end

    def set_result
      @result = history.current
      @accounts = payable_accounts
      @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), zakat_path ], [ t("zakat_payments.new.title"), nil ] ]
    end

    def payment_currency
      @result.currency
    end

    # Cash accounts in the payment currency that the user may write to.
    def payable_accounts
      Current.family.accounts.visible.writable_by(Current.user)
        .where(accountable_type: "Depository", currency: payment_currency)
        .alphabetically
    end

    # A past Zakat date, when paying an earlier year's Zakat late from the
    # history list.
    def past_zakat_date
      date = Date.iso8601(params[:for].to_s)
      date if date < Date.current
    rescue Date::Error
      nil
    end

    # The past Zakat date this payment is for: the one chosen in the history
    # list, else the oldest year still unpaid, since older debts are settled
    # first. Nil pays this year.
    def year_paid_for
      past_zakat_date || history.years.find { |year| year.owed.positive? }&.zakat_date
    end

    # What is left to pay for that year, today's remaining Zakat, or today's
    # estimate when paying early.
    def suggested_amount
      date = year_paid_for
      result = date ? (history.year_on(date)&.result || calculator(date).call) : @result
      (result.due? ? result.remaining_due : result.estimated_due)&.amount&.round(2)
    end

    def history
      @history ||= Zakat::History.new(family: Current.family, user: Current.user)
    end

    def calculator(as_of)
      Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: as_of)
    end

    def record_transaction?
      params.dig(:zakat_payment, :record_transaction) == "1"
    end

    def payment_params
      params.require(:zakat_payment).permit(:amount, :paid_on, :applies_on, :recipient_kind, :recipient_name, :payment_method)
    end
end
