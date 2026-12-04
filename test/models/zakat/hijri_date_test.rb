require "test_helper"

class Zakat::HijriDateTest < ActiveSupport::TestCase
  # Reference dates from AlAdhan (api.aladhan.com gToH).
  KNOWN_DATES = {
    Date.new(2026, 12, 4) => [ 1448, 6, 24 ],
    Date.new(2026, 6, 16) => [ 1448, 1, 1 ]
  }.freeze

  test "converts known Gregorian dates to Hijri" do
    KNOWN_DATES.each do |gregorian, (year, month, day)|
      hijri = Zakat::HijriDate.from_gregorian(gregorian)

      assert_equal [ year, month, day ], [ hijri.year, hijri.month, hijri.day ], "for #{gregorian}"
    end
  end

  test "converts known Hijri dates to Gregorian" do
    KNOWN_DATES.each do |gregorian, (year, month, day)|
      assert_equal gregorian, Zakat::HijriDate.new(year: year, month: month, day: day).to_gregorian
    end
  end

  test "round-trips every day across several 30-year cycles" do
    start = Zakat::HijriDate.new(year: 1400, month: 1, day: 1).to_gregorian
    previous = nil

    (start..start + 365 * 70).each do |date|
      hijri = Zakat::HijriDate.from_gregorian(date)

      assert_equal date, hijri.to_gregorian
      assert_operator hijri, :>, previous if previous
      previous = hijri
    end
  end

  test "years follow the 30-year leap cycle" do
    leap_years = (1..30).select { |year| Zakat::HijriDate.leap_year?(year) }

    assert_equal [ 2, 5, 7, 10, 13, 16, 18, 21, 24, 26, 29 ], leap_years
    assert_equal 30, Zakat::HijriDate.days_in_month(1447, 12) # 1447 is year 7 of its cycle
    assert_equal 29, Zakat::HijriDate.days_in_month(1448, 12)
    assert_equal 29, Zakat::HijriDate.days_in_month(1448, 2)
    assert_equal 30, Zakat::HijriDate.days_in_month(1448, 9)
  end

  test "rejects impossible dates" do
    assert_raises(ArgumentError) { Zakat::HijriDate.new(year: 1448, month: 13, day: 1) }
    assert_raises(ArgumentError) { Zakat::HijriDate.new(year: 1448, month: 2, day: 30) }
    assert_raises(ArgumentError) { Zakat::HijriDate.new(year: 1448, month: 12, day: 30) }
    assert_raises(ArgumentError) { Zakat::HijriDate.new(year: 0, month: 1, day: 1) }
  end

  test "next anniversary is later this Hijri year when the day has not passed" do
    ramadan_first = Zakat::HijriDate.new(year: 1440, month: 9, day: 1)

    assert_equal Zakat::HijriDate.new(year: 1448, month: 9, day: 1).to_gregorian,
      ramadan_first.next_anniversary_after(Date.new(2026, 12, 4))
  end

  test "next anniversary moves to the next Hijri year once the day has passed" do
    muharram_first = Zakat::HijriDate.new(year: 1440, month: 1, day: 1)

    assert_equal Zakat::HijriDate.new(year: 1449, month: 1, day: 1).to_gregorian,
      muharram_first.next_anniversary_after(Date.new(2026, 12, 4))
  end

  test "next anniversary is strictly after the given date" do
    today = Date.new(2026, 12, 4)
    hijri_today = Zakat::HijriDate.from_gregorian(today)

    assert_equal Zakat::HijriDate.new(year: 1449, month: 6, day: 24).to_gregorian,
      hijri_today.next_anniversary_after(today)
  end

  test "day 30 falls back to the last day of a shorter month" do
    last_of_leap_year = Zakat::HijriDate.new(year: 1447, month: 12, day: 30)

    assert_equal Zakat::HijriDate.new(year: 1448, month: 12, day: 29).to_gregorian,
      last_of_leap_year.next_anniversary_after(Date.new(2026, 12, 4))
  end

  test "next occurrence accepts a stored day 30 for a 29-day month" do
    assert_equal Zakat::HijriDate.new(year: 1448, month: 8, day: 29).to_gregorian,
      Zakat::HijriDate.next_occurrence_after(Date.new(2026, 12, 4), month: 8, day: 30)
  end

  test "dates compare chronologically" do
    earlier = Zakat::HijriDate.new(year: 1448, month: 1, day: 30)
    later = Zakat::HijriDate.new(year: 1448, month: 2, day: 1)

    assert_operator earlier, :<, later
    assert_equal "1448-02-01", later.to_s
  end
end
