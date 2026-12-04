class ZakatMailer < ApplicationMailer
  helper ZakatHelper

  # A reminder that the user's yearly Zakat date is near, with today's figure.
  def reminder(setting:)
    @user = setting.user
    @zakat_date = setting.next_zakat_date
    @hijri = Zakat::HijriDate.from_gregorian(@zakat_date)
    @days = setting.reminder_days_before
    @result = Zakat::Calculator.new(family: setting.family, user: @user).call
    @zakat_url = zakat_url

    I18n.with_locale(locale_for(setting)) do
      mail(to: @user.email, subject: t(".subject", count: @days))
    end
  end

  private
    # The language chosen for the Zakat pages, else the user's own.
    def locale_for(setting)
      locale = (setting.locale || setting.user.locale).presence&.to_sym
      I18n.available_locales.include?(locale) ? locale : I18n.default_locale
    end
end
