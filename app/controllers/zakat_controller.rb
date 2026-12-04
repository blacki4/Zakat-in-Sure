class ZakatController < ApplicationController
  def show
    calculator = Zakat::Calculator.new(family: Current.family, user: Current.user, as_of: Date.current)
    @result = calculator.call
    @settings = calculator.settings
    @next_zakat_date = next_zakat_date(@settings)

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]
  end

  private
    # Today counts when it is the Zakat date itself.
    def next_zakat_date(settings)
      return unless settings.zakat_date_set?

      gregorian = Zakat::HijriDate.next_occurrence_after(Date.current - 1, month: settings.hijri_month, day: settings.hijri_day)
      { gregorian: gregorian, hijri: Zakat::HijriDate.from_gregorian(gregorian) }
    end
end
