require "test_helper"

class ZakatAccountRuleTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
  end

  test "default categories follow the account type" do
    assert_equal "cash", ZakatAccountRule.default_category_for(accounts(:depository))
    assert_equal "stocks_long_term", ZakatAccountRule.default_category_for(accounts(:investment))
    assert_equal "crypto", ZakatAccountRule.default_category_for(accounts(:crypto))
    assert_equal "personal_use", ZakatAccountRule.default_category_for(accounts(:property))
    assert_equal "personal_use", ZakatAccountRule.default_category_for(accounts(:vehicle))
    assert_equal "personal_use", ZakatAccountRule.default_category_for(accounts(:other_asset))
    assert_equal "debt_due_now", ZakatAccountRule.default_category_for(accounts(:credit_card))
    assert_equal "debt_due_now", ZakatAccountRule.default_category_for(accounts(:other_liability))
    assert_equal "debt_deferred", ZakatAccountRule.default_category_for(accounts(:loan))
  end

  test "gold and retirement investment subtypes get their own defaults" do
    account = accounts(:investment)

    account.subtype = "gold"
    assert_equal "gold_stored", ZakatAccountRule.default_category_for(account)

    account.subtype = "pension"
    assert_equal "excluded", ZakatAccountRule.default_category_for(account)
  end

  test "a saved rule overrides the default" do
    rule = ZakatAccountRule.create!(family: @family, account: accounts(:property), category: "trade_goods")

    assert_equal "trade_goods", ZakatAccountRule.category_for(accounts(:property), rule)
    assert_equal "personal_use", ZakatAccountRule.category_for(accounts(:property), nil)
  end

  test "category must fit the account classification" do
    assert_not ZakatAccountRule.new(family: @family, account: accounts(:depository), category: "debt_due_now").valid?
    assert_not ZakatAccountRule.new(family: @family, account: accounts(:loan), category: "cash").valid?
    assert ZakatAccountRule.new(family: @family, account: accounts(:loan), category: "debt_due_now").valid?
  end

  test "account must belong to the family" do
    rule = ZakatAccountRule.new(family: families(:empty), account: accounts(:depository), category: "cash")

    assert_not rule.valid?
    assert rule.errors.of_kind?(:account, :invalid)
  end

  test "one rule per account" do
    ZakatAccountRule.create!(family: @family, account: accounts(:depository), category: "cash")

    assert_not ZakatAccountRule.new(family: @family, account: accounts(:depository), category: "cash").valid?
  end

  test "gold or silver with a weight is valued at the day's price for its purity" do
    rule = ZakatAccountRule.new(family: @family, account: accounts(:investment), category: "gold_stored",
                                gold_karat: 21, metal_grams: 100)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal(80), source: "test")
    )

    assert rule.weighed?
    assert_equal :gold, rule.metal
    assert_equal BigDecimal(21) / 24, rule.metal_purity
    assert_equal Money.new(7_000, "USD"), rule.metal_value_on(Date.current, "USD")

    rule.category = "silver_stored"
    assert_equal :silver, rule.metal
    assert_equal 1, rule.metal_purity
  end

  test "a weight must be positive and only counts for gold and silver" do
    rule = ZakatAccountRule.new(family: @family, account: accounts(:investment), category: "gold_stored", metal_grams: 0)
    assert_not rule.valid?

    rule.metal_grams = 5
    rule.category = "stocks_trade"
    assert_not rule.weighed?
  end

  test "metal counts only from the date it was acquired" do
    rule = ZakatAccountRule.new(metal_owned_since: Date.new(2026, 1, 1))

    assert_not rule.held_on?(Date.new(2025, 12, 31))
    assert rule.held_on?(Date.new(2026, 1, 1))
    assert ZakatAccountRule.new.held_on?(Date.new(2000, 1, 1))
  end
end
