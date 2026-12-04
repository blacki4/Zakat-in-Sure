# Emails a reminder to each user whose Zakat date is the number of days away
# they chose in their Zakat settings. Runs daily; each date matches once.
class ZakatReminderJob < ApplicationJob
  queue_as :scheduled

  def perform(date = Date.current)
    ZakatSetting.where.not(reminder_days_before: nil).includes(:user).find_each do |setting|
      next unless setting.reminder_due_on?(date)

      ZakatMailer.reminder(setting: setting).deliver_later
    end
  end
end
