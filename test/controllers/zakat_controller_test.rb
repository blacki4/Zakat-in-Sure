require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
  end

  test "shows the status, nisab and totals" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_response :success
    assert_select "h1", text: I18n.t("zakat.show.title")
    assert_select "dt", text: I18n.t("zakat.show.nisab_value")
    assert_select "dt", text: I18n.t("zakat.show.net_zakatable")
  end

  test "warns when no metal price is available for the nisab" do
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)

    get zakat_url

    assert_response :success
    assert_includes response.body, I18n.t("zakat.show.statuses.needs_input")
    assert_includes response.body, I18n.t("zakat.show.warnings.no_metal_price")
  end

  test "shows the next Zakat date with an approximate Hijri date" do
    stub_metal_price(per_gram: 1)
    ZakatSetting.for(@user).update!(hijri_month: 9, hijri_day: 1)

    get zakat_url

    hijri = Zakat::HijriDate.from_gregorian(Zakat::HijriDate.next_occurrence_after(Date.current - 1, month: 9, day: 1))
    assert_equal 9, hijri.month
    assert_includes response.body, I18n.t("zakat.show.hijri_date_approx",
      day: 1, month: I18n.t("zakat.show.hijri_months.m9"), year: hijri.year)
  end

  test "says when the Zakat date is not set" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_includes response.body, I18n.t("zakat.show.zakat_date_not_set")
  end

  test "requires sign in" do
    reset!

    get zakat_url

    assert_redirected_to new_session_path
  end

  private
    def stub_metal_price(per_gram:)
      Zakat::MetalPrice.stubs(:per_gram).returns(
        Zakat::MetalPrice::Quote.new(metal: :gold, currency: @user.family.currency, date: Date.current,
          per_gram: BigDecimal(per_gram.to_s), source: "test")
      )
    end
end
