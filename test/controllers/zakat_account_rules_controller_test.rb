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
