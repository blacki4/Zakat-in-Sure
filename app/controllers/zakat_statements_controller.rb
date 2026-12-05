# A one-page Zakat statement to print or save as PDF: the answer, how it was
# worked out with the rules and their evidence, past years still owed and the
# payments made. It opens the browser's print dialog (layouts/print).
class ZakatStatementsController < ApplicationController
  include ZakatLocale, ZakatErrorRecovery

  recover_from_zakat_errors

  def show
    history = Zakat::History.new(family: Current.family, user: Current.user)
    @result = history.current
    @years = history.years.select { |year| year.due.positive? }
    @past_owed = history.total_owed
    @walkthrough = Zakat::Walkthrough.new(@result, debt_mode: zakat_setting.debt_mode)
    @payments = Current.family.zakat_payments.for_user(Current.user).credited_on(Date.current).newest_first

    render layout: "print"
  end
end
