require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  PLURAL_KEYS = %w[zero one two few many other].freeze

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
    assert_includes response.body, I18n.t("zakat.show.facts.nisab")
    assert_includes response.body, I18n.t("zakat.show.how_title")
  end

  test "states the method used" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_select "#zakat_method", text: /#{Regexp.escape(I18n.t("zakat_settings.edit.debt_modes.due_now"))}/
    assert_select "#zakat_trust", text: I18n.t("zakat.show.method.trust")
  end

  test "below the nisab shows how much is left to reach it" do
    stub_metal_price(per_gram: 1_000_000)

    get zakat_url

    result = Zakat::Calculator.new(family: @user.family, user: @user, as_of: Date.current).call
    assert_equal :below_nisab, result.status
    assert_includes response.body, I18n.t("zakat.show.statuses.below_nisab")
    assert_includes response.body, I18n.t("zakat.show.headline.below_nisab")
    assert_includes response.body, ApplicationController.helpers.format_money(result.nisab.value)
  end

  test "without a gold price, explains it and offers to retry or pick another nisab" do
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)

    get zakat_url

    assert_response :success
    assert_includes response.body, I18n.t("zakat.show.statuses.needs_input")
    assert_select "[role=alert] h2", text: I18n.t("zakat.problems.no_price.title")
    assert_select "a[href=?]", zakat_path(retry: 1), text: I18n.t("zakat.problems.try_again")
    assert_select "a[href=?]", edit_zakat_settings_path, text: I18n.t("zakat.problems.no_price.use_announced")
  end

  test "Try again asks the price service straight away" do
    stub_metal_price(per_gram: 1)
    Zakat::MetalPrice.expects(:clear_outage!)

    get zakat_url(retry: 1)

    assert_response :success
  end

  test "with an old gold price, says which day's price was used" do
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: @user.family.currency, date: Date.current - 9,
        per_gram: BigDecimal("1"), source: "test", stale: true)
    )

    get zakat_url

    assert_includes response.body, ERB::Util.html_escape(I18n.t("zakat.problems.stale_price", date: I18n.l(Date.current - 9, format: :long)))
  end

  test "an account with no exchange rate is named, with a button to show Zakat in its currency" do
    stub_metal_price(per_gram: 1)
    account = @user.family.accounts.create!(name: "Dinar savings", balance: 500, currency: "JOD",
                                            accountable: Depository.new, owner: @user)
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)

    get zakat_url

    assert_select "[role=alert] h2", text: I18n.t("zakat.problems.no_rate.title")
    assert_select "[role=alert] li", text: account.name
    assert_select "form[action=?] button", zakat_preferences_path, text: I18n.t("zakat.problems.no_rate.show_in", currency: "JOD")
  end

  test "an unexpected error shows a calm retry page instead of crashing" do
    Zakat::History.any_instance.stubs(:current).raises(RuntimeError, "boom")

    get zakat_url

    assert_response :internal_server_error
    assert_select "h2", text: I18n.t("zakat.problems.server.title")
    assert_select "a[href=?]", zakat_path, text: I18n.t("zakat.problems.try_again")
  end

  test "an error in a lazily loaded section stays inside its frame" do
    Zakat::History.any_instance.stubs(:years).raises(RuntimeError, "boom")

    get history_zakat_url, headers: { "Turbo-Frame" => "zakat_history" }

    assert_response :internal_server_error
    assert_select "turbo-frame#zakat_history h2", text: I18n.t("zakat.problems.section.title")
  end

  test "works out the other currencies in the background so switching is instant" do
    stub_metal_price(per_gram: 1)
    Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)

    assert_enqueued_jobs ZakatSetting.for(@user).currency_choices.size - 1, only: ZakatPrefetchJob do
      get zakat_url
    end
  end

  test "lazy sections can recover from a dropped connection" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_select "[data-controller=zakat-frame] turbo-frame#zakat_history[data-zakat-frame-target=frame]"
    assert_select "[data-controller=zakat-frame] template[data-zakat-frame-target=error]"
  end

  test "shows the next Zakat date with an approximate Hijri date" do
    stub_metal_price(per_gram: 1)
    ZakatSetting.for(@user).update!(hijri_month: 9, hijri_day: 1)

    get zakat_url

    hijri = Zakat::HijriDate.from_gregorian(Zakat::HijriDate.next_occurrence_after(Date.current - 1, month: 9, day: 1))
    assert_equal 9, hijri.month
    assert_includes response.body, I18n.t("zakat.show.facts.hijri", day: 1, month: I18n.t("zakat.show.hijri_months.m9"))
  end

  test "says when the Zakat date is not set" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    assert_includes response.body, I18n.t("zakat.show.facts.no_date")
  end

  test "walks through each step with its accounts and the evidence for its rules" do
    stub_metal_price(per_gram: 1)

    get zakat_url

    result = Zakat::Calculator.new(family: @user.family, user: @user, as_of: Date.current).call
    steps = Zakat::Walkthrough.new(result, debt_mode: "due_now").steps
    assert result.line_items.any?, "fixtures should give at least one counted account"
    assert_select "turbo-frame#zakat_explanation" do
      assert_select "ol > li", count: steps.size
      result.line_items.reject { |item| item.converted.amount.zero? }.each do |item|
        assert_select "p", text: item.account_name
        assert_select "p", text: I18n.t("zakat.rules.#{item.rule_id}.name")
      end
      steps.flat_map(&:rule_ids).each { |rule_id| assert_select "li#zakat_rule_#{rule_id}" }
      assert_select "li#zakat_rule_#{result.nisab.rule_id} blockquote", text: I18n.t("zakat.evidence.#{result.nisab.rule_id}.quote", locale: :ar)
    end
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

    # The Shari'ah evidence is shown in Arabic only.
    Zakat::Rules::IDS.each do |id|
      assert I18n.exists?("zakat.evidence.#{id}.meaning", :ar), "ar: rule #{id} evidence meaning"
      assert I18n.exists?("zakat.evidence.#{id}.source", :ar), "ar: rule #{id} evidence source"
    end
  end

  # The Zakat pages can be switched to Arabic, so no English string may be
  # left untranslated (which would show English through the fallback).
  test "every English Zakat string has an Arabic translation" do
    missing = zakat_locale_keys(:en) - zakat_locale_keys(:ar)

    assert_empty missing, "missing from config/locales/views/zakat/ar.yml"
  end

  test "previous years load lazily and list what is still owed" do
    stub_metal_price(per_gram: 1)

    get zakat_url
    assert_select "turbo-frame#zakat_history[loading=lazy][src^='#{history_zakat_path}']"

    get history_zakat_url
    assert_response :success
    assert_select "turbo-frame#zakat_history li#zakat_rule_past_years_owed"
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
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(nil)

    get monthly_zakat_url

    assert_includes response.body, I18n.t("zakat.monthly.unknown")
  end

  test "lists payments for past years with their year, so they can be deleted" do
    stub_metal_price(per_gram: 1)
    applies_on = Date.current - 400
    payment = create_payment(applies_on: applies_on)

    get zakat_url

    year = Zakat::HijriDate.from_gregorian(applies_on).year
    assert_includes response.body, I18n.t("zakat.show.payment_for_year", year: year)
    assert_select "form[action=?]", zakat_payment_path(payment)
  end

  test "a payment before Zakat is due shows what was paid without an amount left" do
    stub_metal_price(per_gram: 1_000_000)
    create_payment(applies_on: Date.current)

    get zakat_url

    paid = I18n.t("zakat.show.paid_only", paid: "")
    assert_includes response.body, paid.delete_suffix(".")
    assert_not_includes response.body, I18n.t("zakat.show.paid_so_far", paid: "", remaining: "").split(".").last.strip
  end

  test "requires sign in" do
    reset!

    get zakat_url

    assert_redirected_to new_session_path
  end

  private
    def create_payment(applies_on:)
      ZakatPayment.create!(family: @user.family, user: @user, amount: 10, currency: @user.family.currency,
                           paid_on: Date.current, applies_on: applies_on, recipient_kind: "person", payment_method: "cash")
    end

    def previous_month_end
      today = Date.current
      today == today.end_of_month ? today : today.prev_month.end_of_month
    end

    def stub_metal_price(per_gram:)
      Zakat::MetalPrice.stubs(:prefetch)
      Zakat::MetalPrice.stubs(:per_gram).returns(
        Zakat::MetalPrice::Quote.new(metal: :gold, currency: @user.family.currency, date: Date.current,
          per_gram: BigDecimal(per_gram.to_s), source: "test")
      )
    end


    # Dotted keys of a Zakat locale file. Plural forms count as one key,
    # since Arabic has more of them than English.
    def zakat_locale_keys(locale)
      data = YAML.load_file(Rails.root.join("config/locales/views/zakat/#{locale}.yml"))
      flatten_locale_keys(data.fetch(locale.to_s))
    end

    def flatten_locale_keys(hash, prefix = nil)
      hash.flat_map do |key, value|
        path = [ prefix, key ].compact.join(".")
        nested = value.is_a?(Hash) && (value.keys - PLURAL_KEYS).any?
        nested ? flatten_locale_keys(value, path) : [ path ]
      end
    end
end
