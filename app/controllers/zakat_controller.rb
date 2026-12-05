class ZakatController < ApplicationController
  include ZakatLocale, ZakatErrorRecovery

  recover_from_zakat_errors
  before_action :retry_price_services, only: :show, if: -> { params[:retry].present? }

  def show
    history = Zakat::History.new(family: Current.family, user: Current.user)
    @result = history.current
    @past_owed = history.total_owed
    @settings = zakat_setting
    @next_zakat_date = next_zakat_date(@settings)
    @walkthrough = Zakat::Walkthrough.new(@result, debt_mode: @settings.debt_mode)
    @payments = Current.family.zakat_payments.for_user(Current.user).newest_first
    ZakatPrefetchJob.look_ahead(Current.user, except: @result.currency)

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
    # "Try again" after a price or exchange-rate outage: ask the services
    # straight away instead of waiting for the pause to end.
    def retry_price_services
      Zakat::MetalPrice.clear_outage!
      Rails.cache.delete(ExchangeRate::Provided::FALLBACK_DOWN_KEY)
    end

    # Today counts when it is the Zakat date itself.
    def next_zakat_date(settings)
      return unless settings.zakat_date_set?

      gregorian = settings.next_zakat_date
      { gregorian: gregorian, hijri: Zakat::HijriDate.from_gregorian(gregorian), days_left: (gregorian - Date.current).to_i }
    end
end
