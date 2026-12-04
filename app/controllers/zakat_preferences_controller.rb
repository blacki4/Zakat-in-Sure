# The currency and language of the Zakat pages, switched from the Zakat page
# itself. They are kept with the user's Zakat settings, so they also apply on
# the next visit and in reminder emails.
class ZakatPreferencesController < ApplicationController
  include ZakatLocale

  def update
    if zakat_setting.update(preference_params)
      redirect_to zakat_path
    else
      redirect_to zakat_path, alert: zakat_setting.errors.full_messages.to_sentence
    end
  end

  private
    def preference_params
      params.require(:zakat_setting).permit(:currency, :locale)
    end
end
