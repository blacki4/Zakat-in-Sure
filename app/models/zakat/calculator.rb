# Computes a user's Zakat from Sure's own records. Nothing is stored: every
# call reads the account balances Sure keeps up to date on each edit, delete
# or import (including past months), so the result is always current.
#
# Method (see docs/zakat.md for sources):
# - one fixed Zakat date; wealth is the balance of each account on that date,
#   converted at that date's rate into the currency the user chose for Zakat
#   (the family currency by default), all combined;
# - each account counts according to its ZakatAccountRule category;
# - due debts are deducted when the user's setting says so;
# - due when net wealth reaches the nisab on the Zakat date and had also
#   reached it one lunar year (354 days) earlier.
module Zakat
  class Calculator
    RATE = BigDecimal("0.025")
    LUNAR_YEAR_DAYS = 354

    # Line item settings per category: [asset kind, rule id].
    ASSET_RULES = {
      "cash" => [ :cash, :cash_full ],
      "gold_stored" => [ :gold, :gold_stored_market_value ],
      "silver_stored" => [ :silver, :silver_stored_market_value ],
      "stocks_trade" => [ :stocks_trade, :stocks_trade_full ],
      "crypto" => [ :crypto, :crypto_market_value ],
      "receivable_collectible" => [ :receivable, :receivable_collectible ],
      "trade_goods" => [ :trade_goods, :trade_goods_market_value ]
    }.freeze

    # Categories that are never counted: [exclusion reason, rule id].
    EXCLUDED_RULES = {
      "gold_jewelry" => [ :exempt_jewelry, :jewelry_exempt ],
      "silver_jewelry" => [ :exempt_jewelry, :jewelry_exempt ],
      "personal_use" => [ :exempt_personal_use, :personal_use_exempt ],
      "receivable_doubtful" => [ :doubtful_receivable, :receivable_doubtful_exempt ],
      "excluded" => [ :unsupported_type, :unsupported_asset_type ]
    }.freeze

    Snapshot = Data.define(:line_items, :deductions, :exclusions, :warnings) do
      def net(currency)
        zero = Money.new(0, currency)
        assets = line_items.sum(zero, &:zakatable)
        debts = deductions.sum(zero, &:deducted)
        [ assets - debts, zero ].max
      end
    end

    MonthlyEstimate = Data.define(:month_end, :zakatable, :nisab, :estimated_zakat, :status)

    attr_reader :family, :user, :as_of

    # past_zakat_owed: Zakat from earlier years still unpaid on this date, in
    # the result currency. It is a debt, so it is taken off this year's wealth
    # (see Zakat::History).
    def initialize(family:, user:, as_of: Date.current, past_zakat_owed: nil)
      @family = family
      @user = user
      @as_of = as_of
      @past_zakat_owed = past_zakat_owed
      @fx_rates = {}
      @nisabs = {}
    end

    def call
      snapshot = with_past_zakat(snapshot_on(as_of))
      nisab = nisab_on(as_of)

      Result.new(
        status: status_for(snapshot, nisab),
        currency: currency,
        as_of: as_of,
        zakat_date: as_of,
        rate: RATE,
        nisab: nisab,
        line_items: snapshot.line_items,
        deductions: snapshot.deductions,
        exclusions: snapshot.exclusions,
        warnings: snapshot.warnings + nisab_warnings(nisab),
        paid: payments_credited_on(as_of)
      )
    end

    # Estimate for each recent month end, as if that day were the Zakat date.
    # Hawl is not checked here; the page labels these figures as estimates.
    def monthly_breakdown(months: 12)
      ends = month_ends(months)
      prefetch_metal_prices(ends)

      ends.map do |month_end|
        net = snapshot_on(month_end).net(currency)
        nisab = nisab_on(month_end)
        status = if nisab.nil? then :needs_input
        elsif net >= nisab.value then :due
        else :below_nisab
        end

        MonthlyEstimate.new(
          month_end: month_end,
          zakatable: net,
          nisab: nisab&.value,
          estimated_zakat: status == :due ? net * RATE : Money.new(0, currency),
          status: status
        )
      end
    end

    def settings
      @settings ||= ZakatSetting.for(user)
    end

    private
      attr_reader :fx_rates

      def currency
        @currency ||= settings.calculation_currency
      end

      # Unpaid Zakat of earlier years is owed to the poor now, so in the
      # Hanbali school it is deducted like any debt due now (al-Mughni).
      def with_past_zakat(snapshot)
        owed = @past_zakat_owed
        return snapshot if owed.nil? || !owed.positive? || settings.debt_mode != "due_now"

        deduction = Result::Deduction.new(
          account_id: nil, account_name: nil, original: owed, converted: owed, valued_on: as_of,
          deducted: owed, rule_id: :past_zakat_deducted
        )
        snapshot.with(deductions: snapshot.deductions + [ deduction ])
      end

      def status_for(snapshot, nisab)
        return :needs_input if nisab.nil?
        return :below_nisab if snapshot.net(currency) < nisab.value
        return :hawl_incomplete unless hawl_complete?

        :due
      end

      # Wealth must also have reached the nisab one lunar year earlier.
      def hawl_complete?
        start_date = as_of - LUNAR_YEAR_DAYS
        start_nisab = nisab_on(start_date)
        return true if start_nisab.nil?

        snapshot_on(start_date).net(currency) >= start_nisab.value
      end

      # ----- Payments -----

      # Payments the user made in the lunar year ending on the date, in the
      # result currency at each payment's date. A payment whose currency has
      # no rate is left out rather than counted at 1.
      def payments_credited_on(date)
        family.zakat_payments.for_user(user).credited_on(date).sum(Money.new(0, currency)) do |payment|
          rate = fx_rate(payment.currency, payment.paid_on)
          rate ? convert(payment.amount_money, rate) : Money.new(0, currency)
        end
      end

      # ----- Wealth on a date -----

      def accounts
        @accounts ||= family.accounts.visible
          .merge(Account.included_in_finances_for(user))
          .includes(:accountable)
          .to_a
      end

      def rules_by_account
        @rules_by_account ||= family.zakat_account_rules.where(account_id: accounts.map(&:id)).index_by(&:account_id)
      end

      def snapshot_on(date)
        balances = balances_on(date)
        items, deductions, exclusions, warnings = [], [], [], []

        accounts.each do |account|
          rule = rules_by_account[account.id]
          category = ZakatAccountRule.category_for(account, rule)
          balance = balances[account.id]
          next if balance.nil? && !rule&.weighed?

          if (excluded = EXCLUDED_RULES[category])
            exclusions << exclusion(account, *excluded)
            next
          end

          if rule&.weighed?
            add_weighed_metal(account, rule, category, date, items, exclusions, warnings)
            next
          end

          rate = fx_rate(account.currency, date)
          if rate.nil?
            exclusions << exclusion(account, :no_exchange_rate, :missing_exchange_rate)
            warnings << Result::Warning.new(code: :no_exchange_rate, account_id: account.id)
            next
          end

          if account.liability?
            add_debt(account, category, balance, rate, date, deductions, exclusions)
          elsif category == "cash" && balance[:total].to_d.negative?
            add_overdraft(account, balance, rate, date, deductions)
          else
            add_asset_lines(account, category, balance, rate, date, items)
          end
        end

        Snapshot.new(line_items: items, deductions: deductions, exclusions: exclusions, warnings: warnings)
      end

      # Latest balance on or before the date, in the account's own currency.
      def balances_on(date)
        rows = Balance.joins(:account)
          .where(account_id: accounts.map(&:id))
          .where("balances.date <= ?", date)
          .where("balances.currency = accounts.currency")
          .select("DISTINCT ON (balances.account_id) balances.*")
          .order("balances.account_id, balances.date DESC")

        by_account = rows.to_h { |b| [ b.account_id, { total: b.end_balance, cash: b.end_cash_balance, date: b.date } ] }

        # Today's figure falls back to the account itself when no row exists yet.
        if date >= Date.current
          accounts.each do |a|
            by_account[a.id] ||= { total: a.balance, cash: a.cash_balance || a.balance, date: date }
          end
        end

        by_account
      end

      def add_asset_lines(account, category, balance, rate, date, items)
        if category == "stocks_long_term"
          add_long_term_investment_lines(account, balance, rate, date, items)
        else
          kind, rule_id = ASSET_RULES.fetch(category)
          items << line_item(account, kind, rule_id, balance[:total], rate, date, ratio: 1)
        end
      end

      # Gold or silver entered by weight counts at that day's price for its
      # weight and purity, whatever the account balance says. Before the date
      # it was acquired it was not owned, so it does not count.
      def add_weighed_metal(account, rule, category, date, items, exclusions, warnings)
        return unless rule.held_on?(date)

        kind, rule_id = ASSET_RULES.fetch(category)
        value = rule.metal_value_on(date, currency)
        if value.nil?
          exclusions << exclusion(account, :no_metal_price, rule_id)
          warnings << Result::Warning.new(code: :no_metal_price, account_id: account.id)
          return
        end

        items << Result::LineItem.new(
          account_id: account.id, account_name: account.name, asset_kind: kind,
          original: value, converted: value, valued_on: date, included_ratio: 1,
          zakatable: value, rule_id: rule_id, quantity_grams: rule.metal_grams.to_d,
          karat: (rule.gold_karat || 24 if rule.metal == :gold)
        )
      end

      # The account's cash is zakatable money. The shares themselves count
      # only in full-value mode; under the default (dividends only) their
      # dividends are already counted as cash wherever they were paid.
      def add_long_term_investment_lines(account, balance, rate, date, items)
        cash = balance[:cash].to_d
        holdings = balance[:total].to_d - cash

        items << line_item(account, :cash, :cash_full, cash, rate, date, ratio: 1) unless cash.zero?

        full = settings.long_term_stocks_mode == "full_value"
        rule_id = full ? :stocks_long_term_full_value : :stocks_long_term_dividends
        items << line_item(account, :stocks_long_term, rule_id, holdings, rate, date, ratio: full ? 1 : 0)
      end

      # A liability balance is what is owed. Zero or negative (an overpaid
      # card, where the bank owes the user) leaves nothing to deduct.
      def add_debt(account, category, balance, rate, date, deductions, exclusions)
        owed = balance[:total].to_d
        return unless owed.positive?

        if category == "debt_due_now" && settings.debt_mode == "due_now"
          deductions << deduction(account, owed, rate, date)
        else
          exclusions << exclusion(account, :deferred_debt, :deferred_debt_not_deducted)
        end
      end

      # An overdrawn cash account is money owed to the bank now.
      def add_overdraft(account, balance, rate, date, deductions)
        return unless settings.debt_mode == "due_now"

        deductions << deduction(account, -balance[:total].to_d, rate, date)
      end

      def deduction(account, owed, rate, date)
        original = Money.new(owed, account.currency)
        converted = convert(original, rate)

        Result::Deduction.new(
          account_id: account.id, account_name: account.name,
          original: original, converted: converted, fx_rate: rate_or_nil(rate),
          valued_on: date, deducted: converted, rule_id: :debt_due_now
        )
      end

      def line_item(account, kind, rule_id, amount, rate, date, ratio:)
        original = Money.new(amount.to_d, account.currency)
        converted = convert(original, rate)
        zakatable_amount = [ converted.amount * ratio, 0 ].max

        Result::LineItem.new(
          account_id: account.id, account_name: account.name, asset_kind: kind,
          original: original, converted: converted, fx_rate: rate_or_nil(rate),
          valued_on: date, included_ratio: ratio,
          zakatable: Money.new(zakatable_amount, currency), rule_id: rule_id
        )
      end

      def exclusion(account, reason, rule_id)
        Result::Exclusion.new(account_id: account.id, account_name: account.name, reason: reason, rule_id: rule_id)
      end

      # ----- Currency -----

      def fx_rate(from, date)
        return BigDecimal(1) if from == currency

        fx_rates[[ from, date ]] ||= begin
          rate = ExchangeRate.find_or_fetch_rate(from: from, to: currency, date: date)&.rate
          rate && rate.to_d.positive? ? rate.to_d : nil
        end
      end

      def convert(money, rate)
        Money.new(money.amount * rate, currency)
      end

      def rate_or_nil(rate)
        rate == 1 ? nil : rate
      end

      # ----- Nisab -----

      def nisab_on(date)
        return @nisabs[date] if @nisabs.key?(date)

        @nisabs[date] =
          if settings.manual_nisab? then manual_nisab(date)
          elsif settings.announced_nisab? then announced_nisab(date)
          else metal_nisab(date)
          end
      end

      def manual_nisab(date)
        amount = Money.new(settings.manual_nisab_amount, settings.manual_nisab_currency)
        fixed_nisab(amount, date, standard: :manual, rule_id: :nisab_manual_amount)
      end

      # The amount the chosen fatwa body had announced by that date, so the
      # lunar-year check uses the previous year's announcement.
      def announced_nisab(date)
        announcement = NisabAnnouncements.for(settings.nisab_authority, on: date)
        return nil if announcement.nil?

        fixed_nisab(announcement.money, date, standard: :announced, rule_id: :nisab_announced, announcement: announcement)
      end

      def fixed_nisab(amount, date, standard:, rule_id:, announcement: nil)
        rate = fx_rate(amount.currency.iso_code, date)
        return nil if rate.nil?

        Result::Nisab.new(
          standard: standard, grams: nil, price_per_gram: nil, price_currency: nil,
          price_date: date, value: convert(amount, rate), rule_id: rule_id, announcement: announcement
        )
      end

      def metal_nisab(date)
        metal = settings.nisab_standard.to_sym
        quote = MetalPrice.per_gram(metal: metal, currency: currency, date: date)
        return nil if quote.nil?

        price = quote.per_gram * settings.nisab_purity
        Result::Nisab.new(
          standard: metal, grams: settings.nisab_grams,
          price_per_gram: Money.new(price, currency), price_currency: currency,
          price_date: quote.date, value: Money.new(price * settings.nisab_grams, currency),
          rule_id: metal == :silver ? :nisab_silver_595g : :nisab_gold_85g
        )
      end

      # One request for the whole series instead of one per month end.
      def prefetch_metal_prices(dates)
        return unless settings.nisab_source == "metal_price"

        MetalPrice.prefetch(metal: settings.nisab_standard.to_sym, currency: currency, dates: dates)
      end

      def nisab_warnings(nisab)
        return [] if nisab

        [ Result::Warning.new(code: settings.nisab_source == "metal_price" ? :no_metal_price : :no_exchange_rate, account_id: nil) ]
      end

      def month_ends(months)
        last = as_of.end_of_month == as_of ? as_of : as_of.prev_month.end_of_month
        (0...months).map { |i| (last << i).end_of_month }.reverse
      end
  end
end
