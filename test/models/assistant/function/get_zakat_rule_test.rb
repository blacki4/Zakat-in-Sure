require "test_helper"

class Assistant::Function::GetZakatRuleTest < ActiveSupport::TestCase
  setup do
    @fn = Assistant::Function::GetZakatRule.new(users(:family_admin))
  end

  test "only accepts rule ids from the registry" do
    schema = @fn.params_schema

    assert_equal Zakat::Rules::IDS.map(&:to_s), schema.dig(:properties, :rule_id, :enum)
    assert_equal [ "rule_id" ], schema[:required]
  end

  test "returns the stored Arabic evidence for a rule" do
    result = @fn.call("rule_id" => "jewelry_exempt")

    assert_equal :jewelry_exempt, result[:rule_id]
    assert_equal I18n.t("zakat.rules.jewelry_exempt.name", locale: :en), result[:name]
    assert_equal I18n.t("zakat.evidence.jewelry_exempt.source", locale: :ar), result.dig(:evidence_ar, :source)
  end

  test "refuses an unknown rule" do
    assert_match "Unknown Zakat rule", @fn.call("rule_id" => "made_up")[:error]
  end
end
