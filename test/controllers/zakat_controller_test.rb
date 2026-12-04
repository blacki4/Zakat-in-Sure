require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in users(:family_admin)
    ensure_tailwind_build
  end

  test "shows the amount due, nisab and totals" do
    get zakat_url

    assert_response :success
    assert_select "h1", text: I18n.t("zakat.show.title")
    assert_select "dt", text: I18n.t("zakat.show.nisab_value")
    assert_select "dt", text: I18n.t("zakat.show.net_zakatable")
    assert_includes response.body, I18n.t("zakat.show.statuses.due")
  end

  test "labels the Hijri Zakat date as approximate" do
    get zakat_url

    assert_includes response.body, "(approx.)"
  end

  test "requires sign in" do
    reset!

    get zakat_url

    assert_redirected_to new_session_path
  end
end
