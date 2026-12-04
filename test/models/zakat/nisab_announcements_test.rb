require "test_helper"

class Zakat::NisabAnnouncementsTest < ActiveSupport::TestCase
  test "a date uses the latest announcement made on or before it" do
    assert_equal 32_000, Zakat::NisabAnnouncements.for(:fatwa_council_48, on: Date.new(2026, 12, 4)).amount
    assert_equal 26_000, Zakat::NisabAnnouncements.for(:fatwa_council_48, on: Date.new(2025, 12, 15)).amount
    assert_equal 7_000, Zakat::NisabAnnouncements.for(:dar_al_ifta_jerusalem, on: Date.new(2026, 12, 4)).amount
  end

  test "no announcement before the first one" do
    assert_nil Zakat::NisabAnnouncements.for(:fatwa_council_48, on: Date.new(2024, 1, 1))
  end

  test "every announcement has a source and an authority with a name in both languages" do
    Zakat::NisabAnnouncements::ALL.each do |announcement|
      assert announcement.source_url.start_with?("https://")
      %i[en ar].each { |locale| assert I18n.exists?("zakat.authorities.#{announcement.authority}", locale) }
    end
  end
end
