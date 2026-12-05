require "test_helper"

class OtherAssetsControllerTest < ActionDispatch::IntegrationTest
  include AccountableResourceInterfaceTest

  setup do
    sign_in @user = users(:family_admin)
    @account = accounts(:other_asset)
  end

  test "gold added as adornment is saved as exempt jewelry with its weight and karat" do
    post other_assets_path, params: new_asset_params.merge(zakat_metal: { metal: "gold", purpose: "adornment", grams: "50", karat: "21" })

    rule = ZakatAccountRule.find_by!(account: Account.find_by!(name: "Wedding gold"))
    assert_equal "gold_jewelry", rule.category
    assert_equal 50, rule.metal_grams
    assert_equal 21, rule.gold_karat
    assert_equal Date.new(2024, 1, 15), rule.metal_owned_since
  end

  test "silver for trade is counted, with no karat" do
    post other_assets_path, params: new_asset_params.merge(zakat_metal: { metal: "silver", purpose: "trade", grams: "", karat: "24" })

    rule = ZakatAccountRule.find_by!(account: Account.find_by!(name: "Wedding gold"))
    assert_equal "silver_stored", rule.category
    assert_nil rule.gold_karat
    assert_nil rule.metal_grams
  end

  test "an asset that is neither gets no Zakat rule" do
    assert_no_difference -> { ZakatAccountRule.count } do
      post other_assets_path, params: new_asset_params.merge(zakat_metal: { metal: "none", purpose: "trade" })
    end
  end

  test "the new asset form asks about gold and silver; editing does not" do
    get new_other_asset_path
    assert_select "input[type=radio][name='zakat_metal[purpose]']", count: ZakatAccountRule::PURPOSES.size

    get edit_other_asset_path(@account)
    assert_select "input[name^='zakat_metal']", count: 0
  end

  private
    def new_asset_params
      { account: { name: "Wedding gold", balance: "5000", currency: "USD", opening_balance_date: "2024-01-15",
                   accountable_type: "OtherAsset" } }
    end
end
