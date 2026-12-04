# A date in the tabular (arithmetic) Islamic calendar. It is an approximation:
# real months start on moon sighting or a national calendar such as Umm
# al-Qura, which can differ by a day or two, so the UI labels these dates
# "approx.".
#
# Uses the 30-year cycle with leap years 2, 5, 7, 10, 13, 16, 18, 21, 24, 26
# and 29 (day 30 added to Dhu al-Hijjah) and the astronomical epoch, Thursday
# 15 July 622 (Julian). That epoch matches AlAdhan on the reference dates in
# the tests; the civil (Friday) epoch would be one day later.
module Zakat
  HijriDate = Data.define(:year, :month, :day) do
    include Comparable

    # Julian Day Number of 1 Muharram 1 AH.
    const_set :EPOCH_JD, 1_948_439
    const_set :DAYS_IN_CYCLE, 10_631 # 30 years

    class << self
      def from_gregorian(date)
        jd = date.jd
        raise ArgumentError, "date is before the Hijri epoch" if jd < self::EPOCH_JD

        year = ((30 * (jd - self::EPOCH_JD)) + 10_646) / self::DAYS_IN_CYCLE
        year -= 1 while year > 1 && jd < first_day_jd(year)
        year += 1 while jd >= first_day_jd(year + 1)

        month = 12.downto(1).find { |m| jd >= month_start_jd(year, m) }
        new(year: year, month: month, day: jd - month_start_jd(year, month) + 1)
      end

      def leap_year?(year)
        ((14 + (11 * year)) % 30) < 11
      end

      def days_in_month(year, month)
        return 30 if month == 12 && leap_year?(year)

        month.odd? ? 30 : 29
      end

      # The first Gregorian date strictly after `date` that falls on Hijri
      # `month` and `day`, for a yearly date stored without a year (such as
      # ZakatSetting#hijri_month/#hijri_day). Day 30 of a month that has only
      # 29 days that year moves to the month's last day, so a Zakat date set
      # on the 30th still recurs every year.
      def next_occurrence_after(date, month:, day:)
        raise ArgumentError, "month must be between 1 and 12" unless (1..12).cover?(month)
        raise ArgumentError, "day must be between 1 and 30" unless (1..30).cover?(day)

        year = from_gregorian(date).year

        loop do
          candidate = new(year: year, month: month, day: [ day, days_in_month(year, month) ].min).to_gregorian
          return candidate if candidate > date

          year += 1
        end
      end

      def month_start_jd(year, month)
        first_day_jd(year) + ((59 * (month - 1)) + 1) / 2
      end

      private
        def first_day_jd(year)
          self::EPOCH_JD + ((year - 1) * 354) + ((3 + (11 * year)) / 30)
        end
    end

    def initialize(year:, month:, day:)
      raise ArgumentError, "year must be a positive integer" unless year.is_a?(Integer) && year >= 1
      raise ArgumentError, "month must be between 1 and 12" unless month.is_a?(Integer) && (1..12).cover?(month)
      unless day.is_a?(Integer) && (1..self.class.days_in_month(year, month)).cover?(day)
        raise ArgumentError, "day #{day.inspect} is not in month #{month} of #{year}"
      end

      super
    end

    def to_gregorian
      Date.jd(self.class.month_start_jd(year, month) + day - 1)
    end

    # The first Gregorian date strictly after `date` that falls on this
    # date's Hijri month and day. See next_occurrence_after.
    def next_anniversary_after(date)
      self.class.next_occurrence_after(date, month: month, day: day)
    end

    def <=>(other)
      return nil unless other.is_a?(self.class)

      [ year, month, day ] <=> [ other.year, other.month, other.day ]
    end

    def to_s
      format("%04d-%02d-%02d", year, month, day)
    end
  end
end
