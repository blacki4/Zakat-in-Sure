require "test_helper"

class Zakat::FitrTest < ActiveSupport::TestCase
  test "one sa' of food per person" do
    assert_equal BigDecimal("10"), Zakat::Fitr.new(people: 4).food_kg
  end

  test "the money value is the announced amount per person times the people" do
    fitr = Zakat::Fitr.new(people: 3, per_person: Money.new(10, "ILS"))

    assert_equal Money.new(30, "ILS"), fitr.total
  end

  test "no money value without an amount, and at least one person" do
    fitr = Zakat::Fitr.new(people: 0, per_person: Money.new(0, "ILS"))

    assert_equal 1, fitr.people
    assert_nil fitr.total
  end
end
