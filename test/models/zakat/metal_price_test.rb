require "test_helper"

class Zakat::MetalPriceTest < ActiveSupport::TestCase
  include ProviderTestHelper

  setup do
    @provider = mock
    @date = Date.new(2026, 12, 3)
  end

  test "converts the stored troy ounce price to a price per gram" do
    store("XAU", "ILS", @date, 11_927)
    @provider.expects(:fetch_exchange_rates).never

    quote = price(:gold, "ILS").quote

    assert_equal "ILS", quote.currency
    assert_equal @date, quote.date
    assert_equal (BigDecimal("11927") / BigDecimal("31.1034768")).round(4), quote.per_gram
  end

  test "fetches the lookback window in one request on a miss and stores it" do
    @provider.expects(:fetch_exchange_rates)
      .with(from: "XAG", to: "USD", start_date: @date - 5, end_date: @date)
      .once
      .returns(rates_response("XAG", "USD", { @date - 1 => 44, @date => 45 }))

    assert_equal (BigDecimal("45") / BigDecimal("31.1034768")).round(4), price(:silver, "USD").quote.per_gram
    assert_equal 2, ExchangeRate.where(from_currency: "XAG", to_currency: "USD").count

    # A second lookup reads the stored price.
    price(:silver, "USD").quote
  end

  test "uses the latest earlier day when the date itself has no price" do
    @provider.expects(:fetch_exchange_rates).returns(rates_response("XAU", "JOD", { @date - 2 => 2_600 }))

    assert_equal @date - 2, price(:gold, "JOD").quote.date
  end

  test "after a failure, stops asking the price service until the pause ends or Try again" do
    Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)
    @provider.expects(:fetch_exchange_rates).once.returns(provider_error_response(StandardError.new("timeout")))

    assert_nil price(:gold, "JOD").quote
    assert Zakat::MetalPrice.outage?
    assert_nil price(:silver, "JOD").quote # no second request

    Zakat::MetalPrice.clear_outage!
    assert_not Zakat::MetalPrice.outage?
  end

  test "falls back to the last known price of the past month, marked stale" do
    store("XAU", "ILS", @date - 12, 12_000)
    @provider.expects(:fetch_exchange_rates).returns(provider_error_response(StandardError.new("down")))

    quote = price(:gold, "ILS").quote

    assert quote.stale
    assert_equal @date - 12, quote.date
  end

  test "a price older than a month is not used" do
    store("XAU", "ILS", @date - 40, 12_000)
    @provider.expects(:fetch_exchange_rates).returns(provider_error_response(StandardError.new("down")))

    assert_nil price(:gold, "ILS").quote
  end

  test "returns nil when the provider fails and nothing is stored" do
    @provider.expects(:fetch_exchange_rates).returns(provider_error_response(StandardError.new("down")))

    assert_nil price(:gold, "JOD").quote
  end

  test "prefetch fetches the missing dates with one request, then not again" do
    dates = [ Date.new(2026, 10, 31), Date.new(2026, 11, 30) ]
    days = (dates.first - 5..dates.last).index_with { 3_000 }
    @provider.expects(:fetch_exchange_rates).once
      .with(from: "XAU", to: "USD", start_date: dates.first - 5, end_date: dates.last)
      .returns(rates_response("XAU", "USD", days))
    Provider::Frankfurter.stubs(:new).returns(@provider)

    Zakat::MetalPrice.prefetch(metal: :gold, currency: "USD", dates: dates)
    Zakat::MetalPrice.prefetch(metal: :gold, currency: "USD", dates: dates)

    assert_equal days.size, ExchangeRate.where(from_currency: "XAU", to_currency: "USD").count
  end

  test "never asks for a future date" do
    @provider.expects(:fetch_exchange_rates)
      .with(from: "XAU", to: "USD", start_date: Date.current - 5, end_date: Date.current)
      .returns(rates_response("XAU", "USD", { Date.current => 3_700 }))

    Zakat::MetalPrice.new(metal: :gold, currency: "USD", date: Date.current + 10, provider: @provider).quote
  end

  test "rejects unknown metals" do
    assert_raises(ArgumentError) { Zakat::MetalPrice.new(metal: :platinum, currency: "USD", date: @date) }
  end

  private
    def price(metal, currency)
      Zakat::MetalPrice.new(metal: metal, currency: currency, date: @date, provider: @provider)
    end

    def store(from, to, date, rate)
      ExchangeRate.create!(from_currency: from, to_currency: to, date: date, rate: rate)
    end

    def rates_response(from, to, rates_by_date)
      provider_success_response(rates_by_date.map do |date, rate|
        Provider::ExchangeRateConcept::Rate.new(date: date, from: from, to: to, rate: rate)
      end)
    end
end
