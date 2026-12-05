class ZakatController < ApplicationController
  include ZakatLocale

  def show
    history = Zakat::History.new(family: Current.family, user: Current.user)
    @result = history.current
    @past_owed = history.total_owed
    @settings = zakat_setting
    @next_zakat_date = next_zakat_date(@settings)
    @walkthrough = Zakat::Walkthrough.new(@result, debt_mode: @settings.debt_mode)
    @payments = Current.family.zakat_payments.for_user(Current.user).credited_on(Date.current).newest_first

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]
  end

  # Loaded lazily into the results page: one calculation per month end.
  def monthly
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @estimates = calculator.monthly_breakdown(months: 12).reverse
    render layout: false
  end

  # Loaded lazily into the results page: one calculation per past Zakat date.
  def history
    @history = Zakat::History.new(family: Current.family, user: Current.user)
    render layout: false
  end

  private
    # Today counts when it is the Zakat date itself.
    def next_zakat_date(settings)
      return unless settings.zakat_date_set?

      gregorian = settings.next_zakat_date
      { gregorian: gregorian, hijri: Zakat::HijriDate.from_gregorian(gregorian), days_left: (gregorian - Date.current).to_i }
    end
end
