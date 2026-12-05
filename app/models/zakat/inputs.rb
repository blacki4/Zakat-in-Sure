# What Zakat calculations for one user read from the database, loaded once and
# shared by every calculation in a request. Zakat::History runs one
# Calculator per past Zakat date; sharing this keeps each extra year to a few
# hash lookups instead of its own balance, payment, rate and price queries.
#
# Nothing outlives the object, so a page always reads the balances Sure has
# just recalculated after an add, edit, delete or import.
module Zakat
  class Inputs
    attr_reader :family, :user

    # currency: work out Zakat in this currency instead of the user's chosen
    # one (ZakatPrefetchJob uses it to look ahead).
    def initialize(family:, user:, currency: nil)
      @family = family
      @user = user
      @currency = currency
      @balances = {}
      @fx_rates = {}
      @nisabs = {}
    end

    def settings
      @settings ||= ZakatSetting.for(user)
    end

    def currency
      @currency ||= settings.calculation_currency
    end

    def accounts
      @accounts ||= family.accounts.visible
        .merge(Account.included_in_finances_for(user))
        .includes(:accountable)
        .to_a
    end

    def rules_by_account
      @rules_by_account ||= family.zakat_account_rules.where(account_id: accounts.map(&:id)).index_by(&:account_id)
    end

    def first_balance_date
      return @first_balance_date if defined?(@first_balance_date)

      @first_balance_date = Balance.where(account_id: accounts.map(&:id)).minimum(:date)
    end

    # Latest balance on or before the date for each account, in the account's
    # own currency: { account_id => { total:, cash:, date: } }.
    def balances_on(date)
      preload_balances([ date ])
      by_account = @balances.fetch(date).dup

      # Today's figure falls back to the account itself when no row exists yet.
      if date >= Date.current
        accounts.each do |a|
          by_account[a.id] ||= { total: a.balance, cash: a.cash_balance || a.balance, date: date }
        end
      end

      by_account
    end

    # One query for any number of dates: for each date and account, the
    # latest balance row on or before it (an index probe per pair).
    def preload_balances(dates)
      missing = dates.uniq - @balances.keys
      return if missing.empty?

      missing.each { |date| @balances[date] = {} }
      return if accounts.empty?

      sql = ActiveRecord::Base.sanitize_sql_array([ <<~SQL, missing, accounts.map(&:id) ])
        SELECT d.on_date, latest.account_id, latest.end_balance, latest.end_cash_balance, latest.date
        FROM unnest(ARRAY[?]::date[]) AS d(on_date)
        CROSS JOIN accounts
        CROSS JOIN LATERAL (
          SELECT balances.account_id, balances.end_balance, balances.end_cash_balance, balances.date
          FROM balances
          WHERE balances.account_id = accounts.id
            AND balances.currency = accounts.currency
            AND balances.date <= d.on_date
          ORDER BY balances.date DESC
          LIMIT 1
        ) latest
        WHERE accounts.id IN (?)
      SQL

      Balance.connection.select_all(sql).cast_values.each do |on_date, account_id, total, cash, date|
        @balances[on_date][account_id] = { total: total, cash: cash, date: date }
      end
    end

    # The user's payments credited to the Zakat due on the date. Read through
    # ZakatPayment.credited_on so the crediting rule lives in one place.
    def payments_credited_on(date)
      @payments ||= {}
      @payments[date] ||= family.zakat_payments.for_user(user).credited_on(date).to_a
    end

    def fx_rate(from, date)
      return BigDecimal(1) if from == currency

      @fx_rates.fetch([ from, date ]) do
        rate = ExchangeRate.find_or_fetch_rate(from: from, to: currency, date: date)&.rate
        @fx_rates[[ from, date ]] = rate && rate.to_d.positive? ? rate.to_d : nil
      end
    end

    # The nisab on a date, worked out once per date by the given block.
    def nisab_on(date)
      @nisabs.fetch(date) { @nisabs[date] = yield }
    end
  end
end
