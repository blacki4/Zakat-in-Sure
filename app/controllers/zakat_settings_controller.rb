class ZakatSettingsController < ApplicationController
  include ZakatLocale

  before_action :set_setting

  def edit
  end

  def update
    if @setting.update(setting_params)
      redirect_to zakat_path, notice: t(".success")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def set_setting
      @setting = zakat_setting
    end

    def setting_params
      permitted = params.require(:zakat_setting).permit(
        :hijri_month, :hijri_day, :nisab_standard, :nisab_gold_karat, :nisab_source, :nisab_choice,
        :manual_nisab_amount, :manual_nisab_currency, :debt_mode, :long_term_stocks_mode, :reminder_days_before
      )
      # A fixed amount only applies when that source is chosen.
      source = permitted[:nisab_choice].present? ? permitted[:nisab_choice].split(":").first : permitted[:nisab_source]
      if source.present? && source != "manual_amount"
        permitted[:manual_nisab_amount] = nil
        permitted[:manual_nisab_currency] = nil
      end
      permitted
    end
end
