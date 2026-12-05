# Zakat al-Fitr for the household. Nothing is stored: the answers come in the
# query string, so the page can be bookmarked or shared and never touches the
# user's accounts.
class ZakatFitrController < ApplicationController
  include ZakatLocale, ZakatErrorRecovery

  recover_from_zakat_errors

  def show
    @currency = zakat_setting.calculation_currency
    @fitr = Zakat::Fitr.new(people: params.fetch(:people, Current.family.users.count), per_person: per_person)

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), zakat_path ], [ t(".title"), nil ] ]
  end

  private
    def per_person
      amount = params[:per_person].to_s.tr(",", ".").to_d
      Money.new(amount, @currency) if amount.positive?
    end
end
