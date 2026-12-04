class ZakatController < ApplicationController
  def show
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @result = calculator.call
    @settings = calculator.settings
    @next_zakat_date = next_zakat_date(@settings)
    @rules_used = rules_used(@result)

    # Accounts with a zero balance add nothing; list them as a count only.
    @counted = @result.line_items.reject { |item| item.converted.amount.zero? }.sort_by { |item| -item.zakatable.amount }
    @hidden_zero_count = @result.line_items.size - @counted.size
    @nisab_progress = nisab_progress(@result)

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]
  end

  # Loaded lazily into the results page: one calculation per month end.
  def monthly
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @estimates = calculator.monthly_breakdown(months: 12).reverse
    render layout: false
  end

  private
    # The rules cited by the result's lines, plus the method rules every
    # calculation applies (rate, combining assets, hawl, conversion date).
    def rules_used(result)
      method_rules = %i[rate_2_5_percent combine_assets_for_nisab hawl_one_lunar_year]
      converted = (result.line_items + result.deductions).any? { |row| row.fx_rate }
      method_rules << :currencies_converted_on_zakat_date if converted

      (result.rule_ids + method_rules).uniq
    end

    # Net wealth as a percentage of the nisab, capped at 100, for the progress bar.
    def nisab_progress(result)
      return nil if result.nisab.nil? || !result.nisab.value.amount.positive?

      [ result.net_zakatable.amount / result.nisab.value.amount * 100, 100 ].min.to_f
    end

    # Today counts when it is the Zakat date itself.
    def next_zakat_date(settings)
      return unless settings.zakat_date_set?

      gregorian = Zakat::HijriDate.next_occurrence_after(Date.current - 1, month: settings.hijri_month, day: settings.hijri_day)
      { gregorian: gregorian, hijri: Zakat::HijriDate.from_gregorian(gregorian) }
    end
end
