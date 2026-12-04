# How each account counts for Zakat. A rule belongs to the account, so it
# applies to every family member who can see that account; only users who
# can edit the account may change it.
class ZakatAccountRulesController < ApplicationController
  def index
    @accounts = Current.user.accessible_accounts.visible.alphabetically.includes(:accountable)
    @writable_ids = Current.family.accounts.writable_by(Current.user).where(id: @accounts.map(&:id)).pluck(:id).to_set
    @rules = Current.family.zakat_account_rules.where(account_id: @accounts.map(&:id)).index_by(&:account_id)

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), zakat_path ], [ t(".title"), nil ] ]
  end

  def update
    account = Current.family.accounts.writable_by(Current.user).find(params[:id])
    rule = Current.family.zakat_account_rules.find_or_initialize_by(account: account)
    rule.assign_attributes(rule_params)
    rule.gold_karat = nil unless rule.category.to_s.start_with?("gold_")

    if rule.save
      redirect_to zakat_accounts_path, notice: t(".success", account: account.name)
    else
      redirect_to zakat_accounts_path, alert: rule.errors.full_messages.to_sentence
    end
  end

  private
    def rule_params
      params.require(:zakat_account_rule).permit(:category, :gold_karat)
    end
end
