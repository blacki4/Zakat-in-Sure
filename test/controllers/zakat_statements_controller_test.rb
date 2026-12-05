require "test_helper"

class ZakatStatementsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    ensure_tailwind_build
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  test "the statement shows the answer, every step and the evidence, ready to print" do
    get zakat_statement_url

    assert_response :success
    result = Zakat::History.new(family: @user.family, user: @user).current
    assert_select "h1.tufte-title", text: I18n.t("zakat_statements.show.title")
    assert_includes response.body, ApplicationController.helpers.format_money(result.amount_due)
    Zakat::Walkthrough.new(result, debt_mode: "due_now").steps.each do |step|
      assert_includes response.body, ERB::Util.html_escape(I18n.t("zakat.walkthrough.steps.#{step.key}.title"))
    end
    assert_select "ul[dir=rtl] li[id^=zakat_rule_]"
    assert_includes response.body, "window.print()"
  end

  test "the statement follows the Zakat language" do
    ZakatSetting.for(@user).update!(locale: "ar")

    get zakat_statement_url

    assert_select "div.tufte-report[dir=rtl][lang=ar] h1", text: I18n.t("zakat_statements.show.title", locale: :ar)
  end

  test "the Zakat page links to the statement in a new tab" do
    get zakat_url

    assert_select "a[href='#{zakat_statement_path}'][target=_blank]"
  end
end
