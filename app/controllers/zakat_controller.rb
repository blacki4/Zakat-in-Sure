class ZakatController < ApplicationController
  def show
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @result = calculator.call
    @settings = calculator.settings
    @next_zakat_date = next_zakat_date(@settings)
    @steps = Zakat::Walkthrough.new(@result, debt_mode: @settings.debt_mode).steps

    # Accounts with a zero balance add nothing; list them as a count only.
    @counted = @result.line_items.reject { |item| item.converted.amount.zero? }.sort_by { |item| -item.zakatable.amount }
    @hidden_zero_count = @result.line_items.size - @counted.size

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]
  end

  # Loaded lazily into the results page: one calculation per month end.
  def monthly
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @estimates = calculator.monthly_breakdown(months: 12).reverse
    render layout: false
  end

  private
    # Today counts when it is the Zakat date itself.
    def next_zakat_date(settings)
      return unless settings.zakat_date_set?

      gregorian = Zakat::HijriDate.next_occurrence_after(Date.current - 1, month: settings.hijri_month, day: settings.hijri_day)
      { gregorian: gregorian, hijri: Zakat::HijriDate.from_gregorian(gregorian) }
    end
end
