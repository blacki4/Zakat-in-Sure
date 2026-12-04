require "test_helper"

# Who can see and change what across the Zakat pages. Fixtures: family_admin
# owns every dylan_family account; family_member has the checking account
# (full control) and the credit card (read only) shared with them; users in
# the empty family share nothing with dylan_family.
class ZakatAccessTest < ActionDispatch::IntegrationTest
  setup do
    ensure_tailwind_build
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  test "another family sees none of this family's accounts in the explanation" do
    sign_in users(:empty)

    get zakat_url

    assert_response :success
    assert_select "turbo-frame#zakat_explanation" do
      account_names.each { |name| assert_select "*", text: /#{Regexp.escape(name)}/, count: 0 }
    end
  end

  test "another family's monthly estimates carry none of this family's wealth" do
    user = users(:empty)
    sign_in user

    get monthly_zakat_url

    assert_response :success
    zero = ApplicationController.helpers.format_money(Money.new(0, user.family.currency))
    assert_select "turbo-frame#zakat_monthly tbody tr" do |rows|
      rows.each { |row| assert_select row, "td", text: zero, minimum: 1 }
    end
  end

  test "another family's page lists none of this family's accounts" do
    sign_in users(:empty)

    get zakat_accounts_url

    assert_response :success
    account_names.each { |name| assert_not_includes response.body, name }
  end

  test "another family cannot change this family's account rules" do
    sign_in users(:empty)

    patch zakat_account_url(accounts(:depository)), params: { zakat_account_rule: { category: "excluded" } }

    assert_response :not_found
    assert_nil ZakatAccountRule.find_by(account: accounts(:depository))
  end

  test "settings belong to the signed-in user, not to others in the family" do
    ZakatSetting.for(users(:family_admin)).update!(hijri_month: 9, hijri_day: 1, nisab_standard: "silver")
    sign_in users(:family_member)

    get edit_zakat_settings_url

    assert_select "select[name='zakat_setting[hijri_month]'] option[selected]", count: 0
    assert_select "select[name='zakat_setting[nisab_standard]'] option[selected][value='gold']"

    patch zakat_settings_url, params: { zakat_setting: { hijri_month: 1, hijri_day: 10 } }

    assert_equal 9, ZakatSetting.find_by!(user: users(:family_admin)).hijri_month
  end

  test "a family member's result counts only the accounts shared with them" do
    sign_in users(:family_member)

    get zakat_url

    member = users(:family_member)
    result = Zakat::Calculator.new(family: member.family, user: member).call
    assert_includes result.line_items.map(&:account_id), accounts(:depository).id

    assert_select "turbo-frame#zakat_explanation" do
      (account_names - [ accounts(:depository).name, accounts(:credit_card).name ]).each do |name|
        assert_select "*", text: /#{Regexp.escape(name)}/, count: 0
      end
    end
  end

  test "a family member can change only accounts they have full control of" do
    sign_in users(:family_member)

    get zakat_accounts_url

    assert_select "form[action='#{zakat_account_path(accounts(:depository))}']"
    assert_select "form[action='#{zakat_account_path(accounts(:credit_card))}']", count: 0
    assert_includes response.body, I18n.t("zakat_account_rules.index.read_only")
    assert_not_includes response.body, accounts(:investment).name

    patch zakat_account_url(accounts(:depository)), params: { zakat_account_rule: { category: "excluded" } }
    assert_equal "excluded", ZakatAccountRule.find_by!(account: accounts(:depository)).category

    patch zakat_account_url(accounts(:credit_card)), params: { zakat_account_rule: { category: "debt_deferred" } }
    assert_response :not_found

    patch zakat_account_url(accounts(:investment)), params: { zakat_account_rule: { category: "excluded" } }
    assert_response :not_found
  end

  private
    def account_names
      users(:family_admin).family.accounts.pluck(:name)
    end
end
