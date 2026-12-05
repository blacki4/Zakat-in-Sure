# The only thing the Zakat UI reads. All amounts the UI shows are Money in
# `currency` (the currency chosen for Zakat, the family currency by default)
# unless a field says it is the original.
# Any conversion from another currency, gold or silver is already done by the
# calculator and recorded on the line item so the page can explain it.
#
# Ruby note: `Data.define` makes small immutable value objects (like a frozen
# struct with keyword arguments).
module Zakat
  class Result
    STATUSES = %i[due below_nisab hawl_incomplete needs_input].freeze

    # What kind of wealth a line is. Decides which Zakat rule applies.
    ASSET_KINDS = %i[
      cash gold silver stocks_trade stocks_long_term crypto receivable trade_goods
    ].freeze

    # Why something is not counted.
    EXCLUSION_REASONS = %i[
      exempt_personal_use exempt_jewelry exempt_rented_property doubtful_receivable
      deferred_debt unsupported_type no_exchange_rate no_metal_price
    ].freeze

    # One counted asset. `original` is the balance in the account's own
    # currency (or the metal quantity); `converted` is the same value in the
    # result currency on `valued_on`. `fx_rate` is nil when no conversion was
    # needed.
    LineItem = Data.define(
      :account_id, :account_name, :asset_kind, :original, :converted,
      :fx_rate, :valued_on, :included_ratio, :zakatable, :rule_id, :quantity_grams, :karat
    ) do
      def initialize(quantity_grams: nil, karat: nil, fx_rate: nil, **rest)
        super(quantity_grams: quantity_grams, karat: karat, fx_rate: fx_rate, **rest)
        raise ArgumentError, "unknown asset_kind #{asset_kind.inspect}" unless ASSET_KINDS.include?(asset_kind)
        raise ArgumentError, "included_ratio must be between 0 and 1" unless (0..1).cover?(included_ratio)
        raise ArgumentError, "unknown rule_id #{rule_id.inspect}" unless Rules::IDS.include?(rule_id)
      end
    end

    # A debt subtracted from zakatable wealth.
    Deduction = Data.define(
      :account_id, :account_name, :original, :converted, :fx_rate, :valued_on,
      :deducted, :rule_id
    ) do
      def initialize(fx_rate: nil, **rest)
        super(fx_rate: fx_rate, **rest)
        raise ArgumentError, "unknown rule_id #{rule_id.inspect}" unless Rules::IDS.include?(rule_id)
      end
    end

    # An account the user can see but that is not counted, and why.
    Exclusion = Data.define(:account_id, :account_name, :reason, :rule_id) do
      def initialize(**rest)
        super
        raise ArgumentError, "unknown reason #{reason.inspect}" unless EXCLUSION_REASONS.include?(reason)
        raise ArgumentError, "unknown rule_id #{rule_id.inspect}" unless Rules::IDS.include?(rule_id)
      end
    end

    # The threshold in use. `standard` is :gold, :silver, :manual (an amount
    # the user entered) or :announced (a fatwa body's announced amount). For metals, `price_per_gram` is the price
    # used and `value` is grams × price in the result currency; for :manual,
    # grams and price are nil.
    # `announcement` is the fatwa body's announcement used, for :announced.
    # `stale` is true when today's metal price could not be fetched and the
    # last known price (from `price_date`) was used instead.
    Nisab = Data.define(
      :standard, :grams, :price_per_gram, :price_currency, :price_date, :value, :rule_id, :announcement, :stale
    ) do
      def initialize(announcement: nil, stale: false, **rest)
        super
      end
    end

    # Soft problems the page shows but that do not stop a result.
    Warning = Data.define(:code, :account_id)

    attr_reader :status, :currency, :as_of, :zakat_date, :rate, :nisab,
                :line_items, :deductions, :exclusions, :warnings,
                :total_assets, :total_deductions, :net_zakatable, :amount_due,
                :estimate, :paid

    def initialize(status:, currency:, as_of:, zakat_date: nil, rate: BigDecimal("0.025"),
                   nisab: nil, line_items: [], deductions: [], exclusions: [], warnings: [],
                   estimate: false, paid: nil)
      raise ArgumentError, "unknown status #{status.inspect}" unless STATUSES.include?(status)

      @status = status
      @currency = currency
      @as_of = as_of
      @zakat_date = zakat_date
      @rate = rate
      @nisab = nisab
      @line_items = line_items.freeze
      @deductions = deductions.freeze
      @exclusions = exclusions.freeze
      @warnings = warnings.freeze
      @estimate = estimate

      @total_assets = sum(line_items.map(&:zakatable))
      @total_deductions = sum(deductions.map(&:deducted))
      @net_zakatable = [ @total_assets - @total_deductions, zero ].max
      @amount_due = status == :due ? @net_zakatable * rate : zero
      @paid = paid || zero
    end

    def due? = status == :due

    # What is still owed after payments already made this lunar year,
    # including payments made early (ta'jil).
    def remaining_due
      [ amount_due - paid, zero ].max
    end

    def fully_paid?
      due? && paid.positive? && remaining_due.zero?
    end

    # Zakat on today's wealth whatever the status, for paying early before
    # the lunar year completes. Nil below the nisab, where paying early is
    # not Zakat.
    def estimated_due
      return nil unless nisab && net_zakatable >= nisab.value

      net_zakatable * rate
    end

    # How much more zakatable wealth would reach the nisab; nil when the nisab
    # is unknown or already reached.
    def remaining_to_nisab
      return nil unless nisab&.value
      return nil if net_zakatable >= nisab.value

      nisab.value - net_zakatable
    end

    # The exchange rate used for each other currency, as { "ILS" => rate },
    # where 1 unit of that currency is `rate` units of the result currency.
    # All conversions use the same date, so each currency has one rate.
    def fx_rates
      (line_items + deductions).select(&:fx_rate)
        .to_h { |item| [ item.original.currency.iso_code, item.fx_rate ] }
    end

    # Every rule the result used, in the order first cited, for the
    # "rules used" panel.
    def rule_ids
      ids = line_items.map(&:rule_id) + deductions.map(&:rule_id) + exclusions.map(&:rule_id)
      ids << nisab.rule_id if nisab
      ids.uniq
    end

    private
      def zero = Money.new(0, currency)

      def sum(moneys) = moneys.reduce(zero, :+)
  end
end
