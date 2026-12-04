# Zakat for each past Zakat date, worked out from Sure's balance history, less
# what was recorded as paid for that year. Zakat left unpaid stays owed in all
# four schools, so the page shows what is still owed and lets the user pay it.
module Zakat
  class History
    Year = Data.define(:zakat_date, :hijri_year, :result) do
      def due = result.amount_due
      def paid = result.paid
      def owed = result.remaining_due
    end

    def initialize(family:, user:, as_of: Date.current, years: 3)
      @family = family
      @user = user
      @as_of = as_of
      @count = years
    end

    # Oldest first.
    def years
      @years ||= past_zakat_dates.reverse.map do |date|
        Year.new(
          zakat_date: date,
          hijri_year: HijriDate.from_gregorian(date).year,
          result: Calculator.new(family: family, user: user, as_of: date).call
        )
      end
    end

    def total_owed
      years.sum(Money.new(0, settings.calculation_currency), &:owed)
    end

    private
      attr_reader :family, :user, :as_of, :count

      def settings
        @settings ||= ZakatSetting.for(user)
      end

      # The user's yearly Hijri Zakat date before today, or one lunar year
      # apart when no date is set.
      def past_zakat_dates
        return (1..count).map { |n| as_of - (n * Calculator::LUNAR_YEAR_DAYS) } unless settings.zakat_date_set?

        hijri_year = HijriDate.from_gregorian(as_of).year
        dates = (hijri_year - count - 1..hijri_year).map { |year| occurrence_in(year) }
        dates.select { |date| date < as_of }.last(count).reverse
      end

      # The Zakat date in a Hijri year; day 30 falls back to the month's end.
      def occurrence_in(year)
        day = [ settings.hijri_day, HijriDate.days_in_month(year, settings.hijri_month) ].min
        HijriDate.new(year: year, month: settings.hijri_month, day: day).to_gregorian
      end
  end
end
