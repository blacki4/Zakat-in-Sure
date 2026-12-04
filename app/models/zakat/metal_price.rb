# Gold and silver prices per gram of pure metal, in any currency, on a date.
#
# Frankfurter (already used by Sure for exchange rates, keyless) quotes XAU
# and XAG per troy ounce. It is called directly rather than through
# ExchangeRate.find_or_fetch_rate because installs configured with the Yahoo
# exchange-rate provider cannot price metals, and that path returns nil
# silently for them.
module Zakat
  class MetalPrice
    GRAMS_PER_TROY_OUNCE = BigDecimal("31.1034768")
    CODES = { gold: "XAU", silver: "XAG" }.freeze
    LOOKBACK_DAYS = 5
    CACHE_TTL = 12.hours

    Quote = Data.define(:metal, :currency, :date, :per_gram, :source)

    class << self
      # Price of one gram of pure metal, or nil when no price can be found.
      def per_gram(metal:, currency:, date:)
        new(metal: metal, currency: currency, date: date).quote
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
      per_ounce, rate_date = cached_ounce_price
      return nil if per_ounce.nil?

      Quote.new(
        metal: metal,
        currency: currency,
        date: rate_date,
        per_gram: (per_ounce / GRAMS_PER_TROY_OUNCE).round(4),
        source: "frankfurter"
      )
    end

    private
      attr_reader :metal, :currency, :date

      def cached_ounce_price
        key = [ "zakat_metal_price", CODES[metal], currency, date.iso8601 ]
        cached = Rails.cache.read(key)
        return cached if cached

        found = fetch_ounce_price
        Rails.cache.write(key, found, expires_in: CACHE_TTL) if found
        found
      end

      # Frankfurter carries rates over weekends, but a single day can still be
      # missing, so walk back a few days before giving up.
      def fetch_ounce_price
        (0..LOOKBACK_DAYS).each do |offset|
          response = provider.fetch_exchange_rate(from: CODES[metal], to: currency, date: date - offset)
          next unless response.success? && response.data&.rate.to_f.positive?

          return [ BigDecimal(response.data.rate.to_s), response.data.date ]
        end

        nil
      end

      # Short timeout and no retries: this runs while a page renders.
      def provider
        @provider ||= Provider::Frankfurter.new(timeout: 5, max_retries: 0)
      end
  end
end
