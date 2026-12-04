require "test_helper"

class ZakatPreferencesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  # ----- Currency -----

  test "choosing a currency keeps it and the page is worked out in it" do
    ExchangeRate.stubs(:find_or_fetch_rate).returns(OpenStruct.new(rate: BigDecimal("0.71")))

    patch zakat_preferences_url, params: { zakat_setting: { currency: "jod" } }

    assert_redirected_to zakat_url
    assert_equal "JOD", ZakatSetting.for(@user).currency

    get zakat_url
    assert_select "select[name='zakat_setting[currency]'] option[selected][value=JOD]"
  end

  test "an unknown currency is refused" do
    patch zakat_preferences_url, params: { zakat_setting: { currency: "ZZZ" } }

    assert_redirected_to zakat_url
    assert_nil ZakatSetting.for(@user).currency
    assert_predicate flash[:alert], :present?
  end

  # ----- Language -----

  test "choosing Arabic shows the Zakat pages in Arabic, right to left" do
    patch zakat_preferences_url, params: { zakat_setting: { locale: "ar" } }
    assert_equal "ar", ZakatSetting.for(@user).locale

    get zakat_url

    assert_select "div[dir=rtl][lang=ar] h1", text: I18n.t("zakat.show.title", locale: :ar)
    assert_select "button", text: I18n.t("zakat.languages.en", locale: :ar)
  end

  test "the rest of the app keeps its own language" do
    ZakatSetting.for(@user).update!(locale: "ar")

    get transactions_url

    assert_response :success
    assert_select "a[href='#{zakat_path}']", text: /#{I18n.t("zakat.nav", locale: :en)}/
    assert_not_includes response.body, I18n.t("zakat.nav", locale: :ar)
  end

  test "a locale parameter still wins over the Zakat language" do
    ZakatSetting.for(@user).update!(locale: "ar")

    get zakat_url(locale: "en")

    assert_select "div[dir=ltr][lang=en] h1", text: I18n.t("zakat.show.title", locale: :en)
  end

  test "only languages the Zakat pages are written in can be chosen" do
    patch zakat_preferences_url, params: { zakat_setting: { locale: "de" } }

    assert_redirected_to zakat_url
    assert_nil ZakatSetting.for(@user).locale
  end
end
