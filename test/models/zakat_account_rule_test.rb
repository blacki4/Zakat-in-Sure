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
end
