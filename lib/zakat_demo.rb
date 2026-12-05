# Builds the family used to present the Zakat feature: an ILS household with
# a JOD savings account (currency conversion), stored gold, exempt jewelry and
# home, a debt due now, a debt due later, fifteen months of balance history,
# a Hijri Zakat date and one Zakat payment made early. Gold coins, silver and
# gold bracelets are entered by weight with three years of history.
#
# Balances come from valuations and Sure's own account sync; nothing writes
# Balance rows. Running it again updates the same records instead of adding
# new ones.
class ZakatDemo
  DEFAULT_EMAIL = "zakat-demo@example.com".freeze
  DEFAULT_DEV_PASSWORD = "ZakatDemo1!".freeze
  FAMILY_NAME = "Zakat Demo".freeze
  HISTORY_MONTHS = 15
  METAL_HISTORY_MONTHS = 36

  # The Central Bank of Jordan has pegged the dinar to the US dollar since
  # 1995 (1 USD = 0.709 JOD). Frankfurter does not quote JOD, so JOD to ILS is
  # derived from its USD to ILS rate for dates that have no stored rate.
  USD_PER_JOD = BigDecimal("1.41044")

  Result = Data.define(:user, :family, :accounts, :payment)

  # Each account's balance HISTORY_MONTHS months ago and today, in its own
  # currency. Months in between are interpolated with a small wobble so the
  # charts and the monthly estimate move.
  ACCOUNTS = [
    { key: :checking, name: "Bank of Palestine Checking", currency: "ILS",
      accountable: -> { Depository.new(subtype: "checking") }, from: 14_000, to: 21_500 },
    { key: :savings, name: "Arab Bank Savings (JOD)", currency: "JOD",
      accountable: -> { Depository.new(subtype: "savings") }, from: 9_000, to: 12_000 },
    { key: :gold, name: "Gold Bars", currency: "ILS",
      accountable: -> { Investment.new(subtype: "gold") }, from: 30_000, to: 38_000 },
    { key: :jewelry, name: "Wedding Jewelry", currency: "ILS",
      accountable: -> { OtherAsset.new }, from: 16_000, to: 19_000, category: "gold_jewelry", gold_karat: 21 },
    { key: :home, name: "Family Home", currency: "ILS",
      accountable: -> { Property.new(subtype: "single_family_home") }, from: 950_000, to: 1_000_000 },
    { key: :credit_card, name: "Visa Card", currency: "ILS",
      accountable: -> { CreditCard.new }, from: 2_100, to: 3_400 },
    { key: :loan, name: "Car Loan", currency: "ILS",
      accountable: -> { Loan.new(subtype: "auto", rate_type: "fixed", interest_rate: 5, term_months: 60) },
      from: 60_000, to: 45_000 },
    # Valued by weight at each day's price (ZakatAccountRule#metal_value_on);
    # the balances are what Sure shows for them.
    { key: :gold_coins, name: "Gold Coins (24k)", currency: "ILS", accountable: -> { OtherAsset.new },
      from: 21_000, to: 40_000, months: METAL_HISTORY_MONTHS,
      category: "gold_stored", gold_karat: 24, metal_grams: 100 },
    { key: :silver, name: "Silver Savings", currency: "ILS", accountable: -> { OtherAsset.new },
      from: 4_200, to: 7_000, months: METAL_HISTORY_MONTHS, category: "silver_stored", metal_grams: 1_500 },
    { key: :gold_bracelets, name: "Gold Bracelets (21k)", currency: "ILS", accountable: -> { OtherAsset.new },
      from: 11_000, to: 21_000, months: METAL_HISTORY_MONTHS,
      category: "gold_jewelry", gold_karat: 21, metal_grams: 60 }
  ].freeze

  def self.password
    ENV["ZAKAT_DEMO_PASSWORD"].presence ||
      (Rails.env.local? ? DEFAULT_DEV_PASSWORD : raise(KeyError, "Set ZAKAT_DEMO_PASSWORD outside development"))
  end

  def initialize(email: ENV.fetch("ZAKAT_DEMO_EMAIL", DEFAULT_EMAIL), password: self.class.password, today: Date.current)
    @email = email
    @password = password
    @today = today
  end

  def call
    user = find_or_create_user!
    family = user.family
    accounts = ACCOUNTS.to_h { |spec| [ spec[:key], find_or_create_account!(family, user, spec) ] }

    accounts.each_value { |account| Sync.create!(syncable: account).perform }
    Sync.create!(syncable: accounts[:savings]).perform if store_jod_rates!

    setting = ZakatSetting.for(user)
    setting.update!(hijri_month: 9, hijri_day: 1)
    payment = record_early_payment!(family, user, accounts[:checking])

    Result.new(user: user, family: family, accounts: accounts, payment: payment)
  end

  private
    attr_reader :email, :password, :today

    def start_date(spec = {})
      today.prev_month(spec[:months] || HISTORY_MONTHS).beginning_of_month
    end

    def find_or_create_user!
      user = User.find_by(email: email)
      if user
        user.update!(password: password)
        return user
      end

      family = Family.create!(name: FAMILY_NAME, currency: "ILS", country: "PS", locale: "en",
                              timezone: "Asia/Hebron", date_format: "%d-%m-%Y")
      family.users.create!(email: email, password: password, first_name: "Malek", last_name: "Demo",
                           role: "admin", onboarded_at: Time.current)
    end

    def find_or_create_account!(family, user, spec)
      account = family.accounts.find_by(name: spec[:name])
      account ||= create_account!(family, user, spec)

      month_points(spec).each do |date, amount|
        result = Account::ReconciliationManager.new(account).reconcile_balance(balance: amount, date: date)
        raise result.error_message unless result.success?
      end

      if spec[:category]
        rule = family.zakat_account_rules.find_or_initialize_by(account: account)
        rule.update!(category: spec[:category], gold_karat: spec[:gold_karat], metal_grams: spec[:metal_grams],
                     metal_owned_since: spec[:metal_grams] && start_date(spec))
      end

      account.reload
    end

    def create_account!(family, user, spec)
      accountable = spec[:accountable].call
      accountable.start_date = start_date if accountable.is_a?(Loan)

      account = family.accounts.new(name: spec[:name], currency: spec[:currency], balance: spec[:to],
                                    cash_balance: spec[:to], accountable: accountable, owner: user)
      Account.transaction do
        account.save!
        result = Account::OpeningBalanceManager.new(account).set_opening_balance(balance: spec[:from], date: start_date(spec))
        raise result.error if result.error
      end
      account
    end

    # Month ends after the opening date, then today. The last point is
    # exactly the target balance.
    def month_points(spec)
      months = spec[:months] || HISTORY_MONTHS
      dates = (1...months).map { |i| start_date(spec).next_month(i).end_of_month }.select { |d| d < today } + [ today ]
      dates.each_with_index.map do |date, i|
        progress = BigDecimal(i + 1) / dates.size
        wobble = i == dates.size - 1 ? 0 : (i.even? ? 1 : -1) * BigDecimal("0.02")
        amount = spec[:from] + (spec[:to] - spec[:from]) * progress
        [ date, (amount * (1 + wobble)).round(2) ]
      end
    end

    def store_jod_rates!
      stored = ExchangeRate.where(from_currency: "JOD", to_currency: "ILS", date: start_date..today).pluck(:date).to_set
      return false if (start_date..today).all? { |date| stored.include?(date) }

      provider = ExchangeRate.provider
      response = provider&.fetch_exchange_rates(from: "USD", to: "ILS", start_date: start_date - 5, end_date: today)
      return false unless response&.success?

      by_date = response.data.to_h { |rate| [ rate.date.to_date, rate.rate.to_d ] }
      rows = (start_date..today).filter_map do |date|
        next if stored.include?(date)

        usd_ils = by_date.select { |d, _| d <= date }.max_by(&:first)&.last
        next unless usd_ils

        { from_currency: "JOD", to_currency: "ILS", date: date, rate: (usd_ils * USD_PER_JOD).round(6) }
      end
      return false if rows.empty?

      ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date])
      true
    end

    # Paid two months before today, which is inside the lunar year before the
    # next Zakat date, so it is credited there as an early payment (ta'jil).
    def record_early_payment!(family, user, account)
      payment = family.zakat_payments.find_or_initialize_by(user: user, recipient_name: "Zakat committee")
      return payment if payment.persisted?

      payment.update!(account: account, amount: 1_000, currency: account.currency, paid_on: today - 60,
                      recipient_kind: "organization", payment_method: "bank_transfer")
      payment.record_transaction!
      Sync.create!(syncable: account).perform
      payment
    end
end
