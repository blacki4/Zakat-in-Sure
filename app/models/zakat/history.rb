# Zakat for every past Zakat date since the user's balance history begins,
# worked out from Sure's balances, less what was recorded as paid for that
# year. Zakat left unpaid stays owed in all four schools, however many years
# pass, so the page shows what is still owed and lets the user pay each year.
#
# Years are worked out oldest first. Each year checks its own hawl (the nisab
# on its Zakat date and one lunar year before), and Zakat still unpaid from
# earlier years is set aside from the later year's wealth before the nisab
# check. This is Imam Ahmad's text in al-Mughni (Kitab al-Zakat): "he sets
# aside the first year's due and pays Zakat on what remains", and debt
# reduces Zakat on cash and trade goods. With exactly the nisab and two
# unpaid years, only one year's Zakat is due.
module Zakat
  class History
    MAX_YEARS = 30

    Year = Data.define(:zakat_date, :hijri_year, :result) do
      def due = result.amount_due
      def paid = result.paid
      def owed = result.remaining_due
    end

    def initialize(family:, user:, as_of: Date.current, years: nil)
      @family = family
      @user = user
      @as_of = as_of
      @count = years
    end

    # Oldest first.
    def years
      @years ||= begin
        carried = zero
        past_zakat_dates.reverse.map do |date|
          result = Calculator.new(family: family, user: user, as_of: date, past_zakat_owed: carried).call
          carried += result.remaining_due
          Year.new(zakat_date: date, hijri_year: HijriDate.from_gregorian(date).year, result: result)
        end
      end
    end

    def total_owed
      years.sum(zero, &:owed)
    end

    # This year's result, with the Zakat still owed from past years taken
    # off as a debt.
    def current
      @current ||= Calculator.new(family: family, user: user, as_of: as_of, past_zakat_owed: total_owed).call
    end

    def year_on(date)
      years.find { |year| year.zakat_date == date }
    end

    private
      attr_reader :family, :user, :as_of

      def settings
        @settings ||= ZakatSetting.for(user)
      end

      def zero
        Money.new(0, settings.calculation_currency)
      end

      # How many years to look back: an explicit count, else every Zakat date
      # since the first balance a lunar year could have been completed on.
      def count
        return @count if @count

        first = first_balance_date
        return 0 if first.nil?

        years = ((as_of - first).to_i / Calculator::LUNAR_YEAR_DAYS)
        years.clamp(0, MAX_YEARS)
      end

      def first_balance_date
        account_ids = family.accounts.visible.merge(Account.included_in_finances_for(user)).pluck(:id)
        Balance.where(account_id: account_ids).minimum(:date)
      end

      # The user's yearly Hijri Zakat date before today, or one lunar year
      # apart when no date is set. Newest first.
      def past_zakat_dates
        return [] if count.zero?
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
