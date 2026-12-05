# How each account counts for Zakat. A rule belongs to the account, so it
# applies to every family member who can see that account; only users who
# can edit the account may change it.
class ZakatAccountRulesController < ApplicationController
  include ZakatLocale, ZakatErrorRecovery

  recover_from_zakat_errors only: :index

  GROUPS = %i[counted debts not_counted].freeze

  def index
    @accounts = Current.user.accessible_accounts.visible.alphabetically.includes(:accountable)
    @writable_ids = Current.family.accounts.writable_by(Current.user).where(id: @accounts.map(&:id)).pluck(:id).to_set
    @rules = Current.family.zakat_account_rules.where(account_id: @accounts.map(&:id)).index_by(&:account_id)
    @groups = group_accounts(@accounts, @rules)
    @weight_values = @rules.values.select(&:weighed?)
      .to_h { |rule| [ rule.account_id, rule.metal_value_on(Date.current, zakat_setting.calculation_currency) ] }

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), zakat_path ], [ t(".title"), nil ] ]
  end

  def update
    account = Current.family.accounts.writable_by(Current.user).find(params[:id])
    rule = Current.family.zakat_account_rules.find_or_initialize_by(account: account)
    rule.assign_attributes(rule_params)
    rule.gold_karat = nil unless rule.category.to_s.start_with?("gold_")
    unless ZakatAccountRule::METAL_CATEGORIES.include?(rule.category)
      rule.metal_grams = nil
      rule.metal_owned_since = nil
    end

    if rule.save
      redirect_to zakat_accounts_path, notice: t(".success", account: account.name)
    else
      redirect_to zakat_accounts_path, alert: rule.errors.full_messages.to_sentence
    end
  end

  private
    # Sections of the page by the effect of each account's current category.
    def group_accounts(accounts, rules)
      grouped = accounts.group_by do |account|
        category = ZakatAccountRule.category_for(account, rules[account.id])
        if category.start_with?("debt_") then :debts
        elsif Zakat::Calculator::EXCLUDED_RULES.key?(category) then :not_counted
        else :counted
        end
      end

      GROUPS.index_with { |group| grouped[group] || [] }
    end

    def rule_params
      params.require(:zakat_account_rule).permit(:category, :gold_karat, :metal_grams, :metal_owned_since)
    end
end
