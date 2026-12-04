require "test_helper"

class Zakat::MetalPriceTest < ActiveSupport::TestCase
  include ProviderTestHelper

  setup do
    @provider = mock
    @date = Date.new(2026, 12, 3)
    Rails.cache.clear
  end

  test "converts the troy ounce price to a price per gram" do
    @provider.expects(:fetch_exchange_rate).with(from: "XAU", to: "ILS", date: @date)
      .returns(rate_response(11_927, @date))

    quote = price(:gold, "ILS").quote

    assert_equal "ILS", quote.currency
    assert_equal @date, quote.date
    assert_equal (BigDecimal("11927") / BigDecimal("31.1034768")).round(4), quote.per_gram
  end

  test "uses XAG for silver" do
    @provider.expects(:fetch_exchange_rate).with(from: "XAG", to: "USD", date: @date)
      .returns(rate_response(45, @date))

    assert_equal (BigDecimal("45") / BigDecimal("31.1034768")).round(4), price(:silver, "USD").quote.per_gram
  end

  test "walks back to an earlier day when a day is missing" do
    @provider.expects(:fetch_exchange_rate).with(from: "XAG", to: "USD", date: @date)
      .returns(provider_error_response(StandardError.new("no data")))
    @provider.expects(:fetch_exchange_rate).with(from: "XAG", to: "USD", date: @date - 1)
      .returns(rate_response(44, @date - 1))

    assert_equal @date - 1, price(:silver, "USD").quote.date
  end

  test "returns nil when no price is found in the lookback window" do
    @provider.stubs(:fetch_exchange_rate).returns(provider_error_response(StandardError.new("down")))

    assert_nil price(:gold, "JOD").quote
  end

  test "caches a found price" do
    with_memory_cache do
      @provider.expects(:fetch_exchange_rate).once.returns(rate_response(3_700, @date))

      2.times { price(:gold, "USD").quote }
    end
  end

  test "never asks for a future date" do
    @provider.expects(:fetch_exchange_rate).with(from: "XAU", to: "USD", date: Date.current)
      .returns(rate_response(3_700, Date.current))

    Zakat::MetalPrice.new(metal: :gold, currency: "USD", date: Date.current + 10, provider: @provider).quote
  end

  test "rejects unknown metals" do
    assert_raises(ArgumentError) { Zakat::MetalPrice.new(metal: :platinum, currency: "USD", date: @date) }
  end

  private
    def price(metal, currency)
      Zakat::MetalPrice.new(metal: metal, currency: currency, date: @date, provider: @provider)
    end

    def rate_response(rate, date)
      provider_success_response(Provider::ExchangeRateConcept::Rate.new(date: date, from: "XAU", to: "USD", rate: rate))
    end

    def with_memory_cache
      original = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      yield
    ensure
      Rails.cache = original
    end
end
