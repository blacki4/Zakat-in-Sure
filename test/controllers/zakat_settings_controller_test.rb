require "test_helper"

class ZakatSettingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
  end

  test "edit shows the form with defaults" do
    get edit_zakat_settings_url

    assert_response :success
    assert_select "select[name='zakat_setting[hijri_month]']"
    assert_select "select[name='zakat_setting[nisab_standard]'] option[selected][value='gold']"
  end

  test "update saves the signed-in user's settings" do
    patch zakat_settings_url, params: { zakat_setting: {
      hijri_month: 9, hijri_day: 1, nisab_standard: "silver", nisab_gold_karat: 21,
      nisab_source: "metal_price", debt_mode: "none", long_term_stocks_mode: "full_value"
    } }

    assert_redirected_to zakat_url
    setting = ZakatSetting.find_by!(user: @user)
    assert_equal [ 9, 1, "silver", "none", "full_value" ],
      [ setting.hijri_month, setting.hijri_day, setting.nisab_standard, setting.debt_mode, setting.long_term_stocks_mode ]
    assert_equal @user.family_id, setting.family_id
  end

  test "update clears a fixed amount when the nisab follows the metal price" do
    patch zakat_settings_url, params: { zakat_setting: {
      nisab_source: "metal_price", manual_nisab_amount: "5000", manual_nisab_currency: "USD"
    } }

    assert_nil ZakatSetting.find_by!(user: @user).manual_nisab_amount
  end

  test "update re-renders the form when a fixed nisab has no amount" do
    patch zakat_settings_url, params: { zakat_setting: { nisab_source: "manual_amount", manual_nisab_amount: "" } }

    assert_response :unprocessable_entity
    assert_nil ZakatSetting.find_by(user: @user)
  end

  test "settings are per user" do
    patch zakat_settings_url, params: { zakat_setting: { hijri_month: 1, hijri_day: 10 } }

    assert_nil ZakatSetting.find_by(user: users(:family_member))
  end
end
