# Works out a user's Zakat in a currency they have not switched to yet, in the
# background, so the exchange rates and gold prices it needs are stored before
# they ask. The first look at years of history in a new currency would
# otherwise wait on one price lookup per past Zakat date; with this, switching
# currency on the Zakat page only reads the database.
class ZakatPrefetchJob < ApplicationJob
  queue_as :low_priority

  # Once a day per user, a job for each currency the Zakat page offers.
  def self.look_ahead(user, except:)
    return unless Rails.cache.write("zakat/prefetch/#{user.id}/#{Date.current}", true, expires_in: 1.day, unless_exist: true)

    (ZakatSetting.for(user).currency_choices - [ except ]).each { |currency| perform_later(user, currency) }
  end

  def perform(user, currency)
    inputs = Zakat::Inputs.new(family: user.family, user: user, currency: currency)
    Zakat::History.new(family: user.family, user: user, currency: currency).current
    Zakat::Calculator.new(family: user.family, user: user, inputs: inputs).monthly_breakdown(months: 12)
  end
end
