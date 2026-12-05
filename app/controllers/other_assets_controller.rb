class OtherAssetsController < ApplicationController
  include AccountableResource

  # Gold or silver added as an other asset is classified for Zakat in the same
  # step: which metal, worn as jewelry or kept for trade or savings, and its
  # weight (ZakatAccountRule.for_new_metal).
  def create
    super
    save_zakat_metal if @account&.persisted?
  end

  private
    def save_zakat_metal
      answers = params.fetch(:zakat_metal, {}).permit(:metal, :purpose, :grams, :karat)
      rule = ZakatAccountRule.for_new_metal(@account, **answers.to_h.symbolize_keys, owned_since: @account.entries.minimum(:date))
      return if rule.nil? || rule.save

      flash[:alert] = t("zakat.new_metal.not_saved", errors: rule.errors.full_messages.to_sentence)
    end
end
