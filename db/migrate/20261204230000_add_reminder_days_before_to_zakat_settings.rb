class AddReminderDaysBeforeToZakatSettings < ActiveRecord::Migration[8.1]
  def change
    # How many days before the yearly Zakat date to email a reminder; nil
    # means no reminder.
    add_column :zakat_settings, :reminder_days_before, :integer
    add_check_constraint :zakat_settings, "reminder_days_before IS NULL OR reminder_days_before IN (1, 7, 30)",
      name: "chk_zakat_settings_reminder_days_before"
  end
end
