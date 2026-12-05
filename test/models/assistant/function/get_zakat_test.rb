require "test_helper"

class Assistant::Function::GetZakatTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    @fn = Assistant::Function::GetZakat.new(@user)
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  test "is listed for the chat and MCP" do
    assert_includes Assistant.function_classes(@user), Assistant::Function::GetZakat
    assert_equal "get_zakat", @fn.name
  end

  test "returns the calculator's figures, not its own" do
    expected = Zakat::History.new(family: @user.family, user: @user).current

    result = @fn.call

    assert_equal expected.status, result[:status]
    assert_equal expected.amount_due.format, result[:amount_due]
    assert_equal expected.rule_ids.sort, (result[:counted] + result[:deducted] + result[:not_counted])
      .map { |line| line[:rule_id] }.push(result.dig(:nisab, :rule_id)).compact.uniq.sort
    assert result[:steps].all? { |step| step[:rule_ids].all? { |id| Zakat::Rules::IDS.include?(id) } }
    assert_equal %w[debt_mode long_term_stocks_mode nisab_source nisab_standard], result[:method].keys.sort
  end
end
