# Gold and silver prices per gram of pure metal, in any currency, on a date.
#
# Frankfurter (already used by Sure for exchange rates, keyless) quotes XAU
# and XAG per troy ounce. It is called directly rather than through
# ExchangeRate.find_or_fetch_rate because installs configured with the Yahoo
# exchange-rate provider cannot price metals, and that path returns nil
# silently for them.
#
# Quotes are stored in Sure's exchange_rates table (XAU and XAG are ISO 4217
# codes), so each day is fetched once and survives restarts, whatever the
# cache store. A miss asks for the whole lookback window in one request.
#
# When the price service fails, pages stop asking it for OUTAGE_PAUSE so a
# page with many dates never waits on it again and again, and a quote falls
# back to the last stored price of the past month, marked stale, so the page
# can say which day's price it used.
module Zakat
  class MetalPrice
    GRAMS_PER_TROY_OUNCE = BigDecimal("31.1034768")
    CODES = { gold: "XAU", silver: "XAG" }.freeze
    LOOKBACK_DAYS = 5
    STALE_DAYS = 31
    OUTAGE_PAUSE = 1.minute
    OUTAGE_KEY = "zakat/metal_price/outage"

    Quote = Data.define(:metal, :currency, :date, :per_gram, :source, :stale) do
      def initialize(stale: false, **rest)
        super
      end
    end

    class << self
      # Price of one gram of pure metal, or nil when no price can be found.
      def per_gram(metal:, currency:, date:)
        new(metal: metal, currency: currency, date: date).quote
      end

      # Makes sure every date has a stored price, fetching the dates that
      # lack one with a single request, so a series of lookups (the monthly
      # breakdown) reads from the database.
      def prefetch(metal:, currency:, dates:)
        missing = dates.reject { |date| new(metal: metal, currency: currency, date: date).stored? }
        return true if missing.empty?

        new(metal: metal, currency: currency, date: missing.max).fetch_range(missing.min - LOOKBACK_DAYS)
      end

      # True for a short while after the price service failed to answer.
      def outage?
        Rails.cache.read(OUTAGE_KEY).present?
      end

      # "Try again": ask the price service on the next lookup.
      def clear_outage!
        Rails.cache.delete(OUTAGE_KEY)
      end
    end

    def initialize(metal:, currency:, date:, provider: nil)
      raise ArgumentError, "unknown metal #{metal.inspect}" unless CODES.key?(metal)

      @metal = metal
      @currency = currency.to_s.upcase
      @date = [ date, Date.current ].min
      @provider = provider
    end

    def quote
      rate = stored_rate || (fetch_range(date - LOOKBACK_DAYS) && stored_rate)
      return build_quote(rate) if rate

      last = last_known_rate
      last && build_quote(last, stale: true)
    end

    def stored?
      stored_rate.present?
    end

    # Fetches the ounce prices from start_date to the quote date and stores
    # them. Returns true when at least one price was stored.
    def fetch_range(start_date)
      return false if self.class.outage?

      response = provider.fetch_exchange_rates(from: code, to: currency, start_date: start_date, end_date: date)
      unless response.success?
        Rails.logger.warn("[Zakat] metal price fetch failed for #{code}/#{currency}: #{response.error&.message}")
        Rails.cache.write(OUTAGE_KEY, true, expires_in: OUTAGE_PAUSE)
        return false
      end

      rows = Array(response.data).filter_map do |rate|
        next if rate.date > date || !rate.rate.to_f.positive?

        { from_currency: code, to_currency: currency, date: rate.date, rate: rate.rate }
      end
      return false if rows.empty?

      ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date])
      true
    end

    private
      attr_reader :metal, :currency, :date

      def code
        CODES[metal]
      end

      # Latest stored price on or before the date, within the lookback window.
      def stored_rate
        latest_rate_between(date - LOOKBACK_DAYS, date)
      end

      # The last price stored in the month before the lookback window, used
      # when no fresh price can be had.
      def last_known_rate
        latest_rate_between(date - STALE_DAYS, date - LOOKBACK_DAYS - 1)
      end

      def latest_rate_between(from, to)
        ExchangeRate.where(from_currency: code, to_currency: currency, date: from..to)
          .where("rate > 0")
          .order(date: :desc)
          .first
      end

      def build_quote(rate, stale: false)
        Quote.new(
          metal: metal,
          currency: currency,
          date: rate.date,
          per_gram: (rate.rate.to_d / GRAMS_PER_TROY_OUNCE).round(4),
          source: "frankfurter",
          stale: stale
        )
      end

      # Short timeout and no retries: this can run while a page renders.
      def provider
        @provider ||= Provider::Frankfurter.new(timeout: 5, max_retries: 0)
      end
  end
end
