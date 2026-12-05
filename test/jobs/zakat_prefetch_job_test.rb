require "test_helper"

class ZakatPrefetchJobTest < ActiveJob::TestCase
  setup do
    @user = users(:family_admin)
    Zakat::MetalPrice.stubs(:prefetch)
    Zakat::MetalPrice.stubs(:per_gram).returns(
      Zakat::MetalPrice::Quote.new(metal: :gold, currency: "EUR", date: Date.current, per_gram: BigDecimal("1"), source: "test")
    )
  end

  test "works out Zakat in the given currency, storing the rates it needs" do
    ExchangeRate.expects(:find_or_fetch_rate).with { |args| args[:to] == "EUR" }.at_least_once
      .returns(OpenStruct.new(rate: BigDecimal("0.9")))

    ZakatPrefetchJob.perform_now(@user, "EUR")
  end

  test "looks ahead once a day, for every offered currency but the one shown" do
    Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)
    choices = ZakatSetting.for(@user).currency_choices

    assert_enqueued_jobs choices.size - 1, only: ZakatPrefetchJob do
      ZakatPrefetchJob.look_ahead(@user, except: @user.family.currency)
      ZakatPrefetchJob.look_ahead(@user, except: @user.family.currency)
    end
  end
end
