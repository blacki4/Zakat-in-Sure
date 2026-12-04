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
    assert_select "[role=progressbar][aria-label=?]", I18n.t("zakat.show.progress_label")
    assert_select "dt", text: /#{Regexp.escape(I18n.t("zakat.show.equation.net"))}/
  end

  test "below the nisab shows how much is left to reach it" do
    stub_metal_price(per_gram: 1_000_000)

    get zakat_url

    result = Zakat::Calculator.new(family: @user.family, user: @user, as_of: Date.current).call
    assert_equal :below_nisab, result.status
    assert_includes response.body, I18n.t("zakat.show.statuses.below_nisab")
    assert_includes response.body, I18n.t("zakat.show.progress_label")
    assert_includes response.body, ApplicationController.helpers.format_money(result.remaining_to_nisab)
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

  test "explains each counted account with its rule, and lists the rules used" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    result = Zakat::Calculator.new(family: @user.family, user: @user, as_of: Date.current).call
    assert result.line_items.any?, "fixtures should give at least one counted account"
    assert_select "turbo-frame#zakat_explanation" do
      result.line_items.reject { |item| item.converted.amount.zero? }.each do |item|
        assert_select "p", text: item.account_name
        assert_select "p", text: /#{Regexp.escape(I18n.t("zakat.rules.#{item.rule_id}.name"))}/
      end
    end
    assert_select "li#zakat_rule_rate_2_5_percent"
    assert_select "li#zakat_rule_#{result.nisab.rule_id}"
  end

  test "every rule, asset kind and exclusion reason has en and ar text" do
    %i[en ar].each do |locale|
      Zakat::Rules::IDS.each do |id|
        assert I18n.exists?("zakat.rules.#{id}.name", locale), "#{locale}: rule #{id} name"
        assert I18n.exists?("zakat.rules.#{id}.description", locale), "#{locale}: rule #{id} description"
      end
      Zakat::Result::ASSET_KINDS.each { |kind| assert I18n.exists?("zakat.asset_kinds.#{kind}", locale), "#{locale}: #{kind}" }
      Zakat::Result::EXCLUSION_REASONS.each { |reason| assert I18n.exists?("zakat.exclusion_reasons.#{reason}", locale), "#{locale}: #{reason}" }
      ZakatAccountRule::CATEGORIES.each { |category| assert I18n.exists?("zakat.categories.#{category}", locale), "#{locale}: #{category}" }
    end
  end

  test "the results page loads the monthly estimates lazily" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_select "turbo-frame#zakat_monthly[loading=lazy][src^='#{monthly_zakat_path}']"
  end

  test "monthly shows twelve month ends, newest first, labelled as an estimate" do
    stub_metal_price(per_gram: 1)

    get monthly_zakat_url

    assert_response :success
    assert_select "turbo-frame#zakat_monthly" do
      assert_select "tbody tr", count: 12
      assert_select "tbody tr:first-child th", text: I18n.l(previous_month_end, format: :long)
    end
    assert_includes response.body, I18n.t("zakat.monthly.estimate")
  end

  test "monthly marks the nisab unknown when no metal price is available" do
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)

    get monthly_zakat_url

    assert_includes response.body, I18n.t("zakat.monthly.unknown")
  end

  test "requires sign in" do
    reset!

    get zakat_url

    assert_redirected_to new_session_path
  end

  private
    def previous_month_end
      today = Date.current
      today == today.end_of_month ? today : today.prev_month.end_of_month
    end

    def stub_metal_price(per_gram:)
      Zakat::MetalPrice.stubs(:per_gram).returns(
        Zakat::MetalPrice::Quote.new(metal: :gold, currency: @user.family.currency, date: Date.current,
          per_gram: BigDecimal(per_gram.to_s), source: "test")
      )
    end
end
