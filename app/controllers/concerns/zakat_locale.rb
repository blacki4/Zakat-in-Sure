# The Zakat pages can be read in a language of their own, chosen on the Zakat
# page and kept in the user's Zakat settings, without changing the language
# of the rest of the app. A ?locale= parameter still wins, as everywhere.
module ZakatLocale
  extend ActiveSupport::Concern

  included do
    around_action :switch_to_zakat_locale
  end

  private
    def switch_to_zakat_locale(&action)
      locale = locale_from_param || zakat_setting.locale&.to_sym
      locale ? I18n.with_locale(locale, &action) : yield
    end

    def zakat_setting
      @zakat_setting ||= ZakatSetting.for(Current.user)
    end
end
