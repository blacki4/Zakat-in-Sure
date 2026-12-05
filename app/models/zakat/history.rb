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

    def initialize(family:, user:, as_of: Date.current, years: nil, currency: nil)
      @family = family
      @user = user
      @as_of = as_of
      @count = years
      @inputs = Inputs.new(family: family, user: user, currency: currency)
    end

    # Oldest first.
    def years
      @years ||= begin
        earlier = []
        dates = past_zakat_dates.reverse
        preload_balances(dates)
        dates.map do |date|
          calculation = calculator(date, unpaid_on(date, earlier))
          result = calculation.call
          earlier << [ calculation, result ]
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
      @current ||= calculator(as_of, total_owed).call
    end

    def year_on(date)
      years.find { |year| year.zakat_date == date }
    end

    private
      attr_reader :family, :user, :as_of, :inputs

      delegate :settings, :first_balance_date, to: :inputs

      def calculator(date, past_zakat_owed)
        Calculator.new(family: family, user: user, as_of: date, past_zakat_owed: past_zakat_owed, inputs: inputs)
      end

      # Every date the years and this year read: each Zakat date and the start
      # of its lunar year (the hawl check).
      def preload_balances(dates)
        dates = (dates + [ as_of ]).flat_map { |date| [ date, date - Calculator::LUNAR_YEAR_DAYS ] }
        inputs.preload_balances(dates)
      end

      # Zakat of earlier years still unpaid on a later Zakat date. A payment
      # made after that date was still owed on it, so paying an old year late
      # does not raise the years after it.
      def unpaid_on(date, earlier)
        earlier.sum(zero) do |calculation, result|
          [ result.amount_due - calculation.paid_by(date), zero ].max
        end
      end

      def zero
        Money.new(0, inputs.currency)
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
