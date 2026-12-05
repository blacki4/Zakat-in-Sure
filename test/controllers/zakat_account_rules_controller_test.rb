require "test_helper"

class ZakatAccountRulesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
  end

  test "index lists accounts with their category in effect" do
    get zakat_accounts_url

    assert_response :success
    assert_includes response.body, accounts(:depository).name
    assert_select "select[name='zakat_account_rule[category]'] option[selected][value='cash']"
  end

  test "update stores a category for the account" do
    account = accounts(:property)

    patch zakat_account_url(account), params: { zakat_account_rule: { category: "trade_goods" } }

    assert_redirected_to zakat_accounts_url
    rule = ZakatAccountRule.find_by!(account: account)
    assert_equal "trade_goods", rule.category
    assert_equal @user.family_id, rule.family_id
  end

  test "update keeps a karat only for gold" do
    account = accounts(:investment)

    patch zakat_account_url(account), params: { zakat_account_rule: { category: "gold_stored", gold_karat: 21 } }
    assert_equal 21, ZakatAccountRule.find_by!(account: account).gold_karat

    patch zakat_account_url(account), params: { zakat_account_rule: { category: "stocks_trade", gold_karat: 21 } }
    assert_nil ZakatAccountRule.find_by!(account: account).gold_karat
  end

  test "update stores a weight for gold and drops it for other categories" do
    account = accounts(:investment)

    patch zakat_account_url(account), params: { zakat_account_rule: {
      category: "gold_stored", gold_karat: 21, metal_grams: "250.5", metal_owned_since: "2025-03-01" } }
    rule = ZakatAccountRule.find_by!(account: account)
    assert_equal BigDecimal("250.5"), rule.metal_grams
    assert_equal Date.new(2025, 3, 1), rule.metal_owned_since

    patch zakat_account_url(account), params: { zakat_account_rule: { category: "stocks_trade", metal_grams: "250.5" } }
    assert_nil rule.reload.metal_grams
    assert_nil rule.metal_owned_since
  end

  test "index offers weight fields for gold accounts" do
    ZakatAccountRule.create!(family: @user.family, account: accounts(:investment), category: "gold_stored")
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)

    get zakat_accounts_url

    assert_select "input[name='zakat_account_rule[metal_grams]']", count: 1
    assert_select "input[name='zakat_account_rule[metal_owned_since]']", count: 1
  end

  test "update rejects an asset category on a liability" do
    patch zakat_account_url(accounts(:credit_card)), params: { zakat_account_rule: { category: "cash" } }

    assert_redirected_to zakat_accounts_url
    assert flash[:alert].present?
    assert_nil ZakatAccountRule.find_by(account: accounts(:credit_card))
  end

  test "another family cannot change or see this family's accounts" do
    reset!
    sign_in users(:empty)

    patch zakat_account_url(accounts(:depository)), params: { zakat_account_rule: { category: "excluded" } }
    assert_response :not_found
    assert_nil ZakatAccountRule.find_by(account: accounts(:depository))

    get zakat_accounts_url
    assert_not_includes response.body, accounts(:depository).name
  end
end
