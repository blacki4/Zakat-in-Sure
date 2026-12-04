require "test_helper"

class ZakatSettingTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
  end

  test "for builds an unsaved row with defaults when none exists" do
    setting = ZakatSetting.for(@user)

    assert setting.new_record?
    assert_equal @user.family_id, setting.family_id
    assert_equal "gold", setting.nisab_standard
    assert_equal 24, setting.nisab_gold_karat
    assert_equal "metal_price", setting.nisab_source
    assert_equal "due_now", setting.debt_mode
    assert_equal "dividends_only", setting.long_term_stocks_mode
    assert_not setting.zakat_date_set?
  end

  test "the Zakat currency is stored upper case and falls back to the family currency" do
    setting = ZakatSetting.for(@user)
    assert_equal @user.family.currency, setting.calculation_currency

    setting.currency = " jod "
    assert_equal "JOD", setting.currency
    assert_equal "JOD", setting.calculation_currency

    setting.currency = ""
    assert_nil setting.currency
  end

  test "only known currencies and the languages the Zakat pages are written in are accepted" do
    setting = ZakatSetting.for(@user)

    setting.currency = "ZZZ"
    assert_not setting.valid?
    assert setting.errors.added?(:currency, :inclusion)

    setting.currency = "EUR"
    setting.locale = "de"
    assert_not setting.valid?

    setting.locale = "ar"
    assert setting.valid?
  end

  test "currency choices start with the family currency and keep the current choice" do
    setting = ZakatSetting.for(@user)
    setting.currency = "CHF"

    choices = setting.currency_choices

    assert_equal @user.family.currency, choices.first
    assert_includes choices, "CHF"
    assert_includes choices, "JOD"
    assert_equal choices.uniq, choices
  end

  test "for returns the saved row" do
    saved = ZakatSetting.create!(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1)

    assert_equal saved, ZakatSetting.for(@user)
    assert ZakatSetting.for(@user).zakat_date_set?
  end

  test "one row per user" do
    ZakatSetting.create!(family: @user.family, user: @user)

    assert_not ZakatSetting.new(family: @user.family, user: @user).valid?
  end

  test "user must belong to the family" do
    setting = ZakatSetting.new(family: families(:empty), user: @user)

    assert_not setting.valid?
    assert setting.errors.of_kind?(:user, :invalid)
  end

  test "rejects values outside the supported options" do
    assert_not ZakatSetting.new(family: @user.family, user: @user, nisab_standard: "platinum").valid?
    assert_not ZakatSetting.new(family: @user.family, user: @user, hijri_month: 13).valid?
    assert_not ZakatSetting.new(family: @user.family, user: @user, hijri_day: 31).valid?
    assert_not ZakatSetting.new(family: @user.family, user: @user, nisab_gold_karat: 14).valid?
  end

  test "manual nisab needs an amount and a currency" do
    setting = ZakatSetting.new(family: @user.family, user: @user, nisab_source: "manual_amount")
    assert_not setting.valid?

    setting.manual_nisab_amount = 32_000
    setting.manual_nisab_currency = "ILS"
    assert setting.valid?
  end

  test "nisab choice sets the source and the announcing authority" do
    setting = ZakatSetting.new(family: @user.family, user: @user, nisab_choice: "announced:dar_al_ifta_jerusalem")

    assert setting.valid?
    assert setting.announced_nisab?
    assert_equal "dar_al_ifta_jerusalem", setting.nisab_authority
    assert_equal "announced:dar_al_ifta_jerusalem", setting.nisab_choice

    setting.nisab_choice = "metal_price"
    assert_nil setting.nisab_authority
    assert_not ZakatSetting.new(family: @user.family, user: @user, nisab_choice: "announced:unknown_body").valid?
  end

  test "a reminder is due the chosen number of days before the next Zakat date" do
    setting = ZakatSetting.new(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1, reminder_days_before: 7)
    zakat_date = setting.next_zakat_date(on: Date.new(2026, 12, 4))

    assert setting.reminder_due_on?(zakat_date - 7)
    assert_not setting.reminder_due_on?(zakat_date - 6)
    assert_not ZakatSetting.new(family: @user.family, user: @user, reminder_days_before: 5).valid?
  end

  test "nisab grams and purity follow the standard" do
    gold = ZakatSetting.new(nisab_standard: "gold", nisab_gold_karat: 21)
    silver = ZakatSetting.new(nisab_standard: "silver")

    assert_equal 85, gold.nisab_grams
    assert_equal BigDecimal("0.875"), gold.nisab_purity
    assert_equal 595, silver.nisab_grams
    assert_equal 1, silver.nisab_purity
  end
end
