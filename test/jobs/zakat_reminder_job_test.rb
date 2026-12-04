require "test_helper"

class ZakatReminderJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @user = users(:family_admin)
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "USD", date: Date.current, per_gram: BigDecimal(1), source: "test")
    )
  end

  test "emails the user when their Zakat date is the chosen number of days away" do
    setting = ZakatSetting.create!(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1, reminder_days_before: 7)
    reminder_day = setting.next_zakat_date - 7

    assert_enqueued_emails 1 do
      ZakatReminderJob.perform_now(reminder_day)
    end
    assert_no_enqueued_emails do
      ZakatReminderJob.perform_now(reminder_day + 1)
    end
  end

  test "sends nothing without a reminder or a Zakat date" do
    ZakatSetting.create!(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1)

    assert_no_enqueued_emails do
      ZakatReminderJob.perform_now(Date.current)
    end
  end

  test "the reminder names the date and links to the Zakat page" do
    setting = ZakatSetting.create!(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1, reminder_days_before: 30)

    email = ZakatMailer.reminder(setting: setting)

    assert_equal [ @user.email ], email.to
    assert_equal I18n.t("zakat_mailer.reminder.subject", count: 30), email.subject
    assert_includes email.text_part.body.to_s, I18n.t("zakat.show.hijri_months.m9")
    assert_includes email.html_part.body.to_s, "/zakat"
  end

  test "the reminder is written in the language chosen for the Zakat pages" do
    setting = ZakatSetting.create!(family: @user.family, user: @user, hijri_month: 9, hijri_day: 1,
                                   reminder_days_before: 7, locale: "ar")

    email = ZakatMailer.reminder(setting: setting)

    assert_equal I18n.t("zakat_mailer.reminder.subject", count: 7, locale: :ar), email.subject
    assert_includes email.html_part.body.to_s, 'dir="rtl"'
  end
end
