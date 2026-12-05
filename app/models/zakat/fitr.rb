# Zakat al-Fitr: one sa' of staple food for every person a household head
# supports, due before the Eid prayer. Unlike Zakat on wealth it does not
# depend on balances, so it is worked out from two answers: how many people,
# and (for those who follow the view that its value may be paid) the money
# value of one sa' announced locally.
module Zakat
  class Fitr
    # One sa' in kilograms. Scholars' estimates range from about 2.04 to 3 kg
    # depending on the food; 2.5 kg is the common rounded figure.
    SA_KG = BigDecimal("2.5")
    MAX_PEOPLE = 50

    attr_reader :people, :per_person

    # per_person: the money value of one sa', or nil when the user pays in food.
    def initialize(people:, per_person: nil)
      @people = people.to_i.clamp(1, MAX_PEOPLE)
      @per_person = per_person if per_person&.positive?
    end

    def food_kg
      SA_KG * people
    end

    def total
      per_person && per_person * people
    end
  end
end
