require "test_helper"

class ZakatFitrControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
  end

  test "starts with one person per family member and food only" do
    get zakat_fitr_url

    assert_response :success
    assert_select "input[name=people][value=?]", @user.family.users.count.to_s
    assert_includes response.body, I18n.t("zakat_fitr.show.money_missing")
  end

  test "works out food and money for the household" do
    get zakat_fitr_url(people: 4, per_person: "12.5")

    assert_select "p", text: I18n.t("zakat_fitr.show.kg", kg: "10")
    assert_includes response.body, Money.new(50, ZakatSetting.for(@user).calculation_currency).format
  end

  test "shows the evidence in Arabic on the English page" do
    get zakat_fitr_url

    assert_select "blockquote[lang=ar], [lang=ar] blockquote", text: I18n.t("zakat_fitr.show.evidence.quote", locale: :ar)
  end
end
