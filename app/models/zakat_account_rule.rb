# How one account counts for Zakat. Optional: without a row the account gets
# the default category for its type, so Zakat works before the user
# classifies anything.
class ZakatAccountRule < ApplicationRecord
  CATEGORIES = %w[
    cash gold_stored gold_jewelry silver_stored silver_jewelry
    stocks_trade stocks_long_term crypto
    receivable_collectible receivable_doubtful trade_goods personal_use
    debt_due_now debt_deferred excluded
  ].freeze

  ASSET_CATEGORIES = %w[
    cash gold_stored gold_jewelry silver_stored silver_jewelry
    stocks_trade stocks_long_term crypto
    receivable_collectible receivable_doubtful trade_goods personal_use excluded
  ].freeze

  LIABILITY_CATEGORIES = %w[debt_due_now debt_deferred excluded].freeze

  # Categories that can be entered by weight instead of by balance.
  METAL_CATEGORIES = %w[gold_stored gold_jewelry silver_stored silver_jewelry].freeze

  GOLD_KARATS = ZakatSetting::GOLD_KARATS

  # The questions asked when gold or silver is added as an other asset.
  METALS = %w[gold silver].freeze
  # Worn as jewelry (zeenah: not counted) or kept for trade or savings
  # (counted at market value).
  PURPOSES = %w[adornment trade].freeze

  # Investment subtypes held in retirement or pension wrappers. Their Zakat
  # ruling is outside what this feature supports, so they default to excluded.
  RETIREMENT_INVESTMENT_SUBTYPES = %w[
    401k roth_401k 403b 457b tsp ira roth_ira sep_ira simple_ira sipp
    workplace_pension_uk rrsp lira rrif lif lrif prif rlif dpsp prpp super smsf
    pillar_3a riester nps apy epf pension retirement
  ].freeze

  belongs_to :family
  belongs_to :account

  validates :account_id, uniqueness: true
  validates :category, inclusion: { in: CATEGORIES }
  validates :gold_karat, inclusion: { in: GOLD_KARATS }, allow_nil: true
  validates :metal_grams, numericality: { greater_than: 0 }, allow_nil: true
  validate :account_belongs_to_family
  validate :category_matches_classification

  # The rule for gold or silver added as an other asset, from the answers to
  # "which metal", "worn or for trade" and, optionally, its weight. Nil when
  # the asset is neither gold nor silver.
  def self.for_new_metal(account, metal: nil, purpose: nil, grams: nil, karat: nil, owned_since: nil)
    return unless METALS.include?(metal)

    use = purpose == "adornment" ? "jewelry" : "stored"
    account.family.zakat_account_rules.new(
      account: account,
      category: "#{metal}_#{use}",
      gold_karat: metal == "gold" ? karat.presence&.to_i : nil,
      metal_grams: grams.presence,
      metal_owned_since: owned_since
    )
  end

  # The category an account gets when the user has not chosen one.
  def self.default_category_for(account)
    case account.accountable_type
    when "Depository" then "cash"
    when "Investment"
      if account.subtype == "gold" then "gold_stored"
      elsif RETIREMENT_INVESTMENT_SUBTYPES.include?(account.subtype) then "excluded"
      else "stocks_long_term"
      end
    when "Crypto" then "crypto"
    when "Property", "Vehicle", "OtherAsset" then "personal_use"
    when "CreditCard", "OtherLiability" then "debt_due_now"
    when "Loan" then "debt_deferred"
    else "excluded"
    end
  end

  def self.categories_for(account)
    account.liability? ? LIABILITY_CATEGORIES : ASSET_CATEGORIES
  end

  # The category in effect for an account, given an optional rule row.
  def self.category_for(account, rule = nil)
    rule&.category || default_category_for(account)
  end

  # Gold or silver the user entered by weight, valued at the day's price.
  def weighed?
    metal_grams.present? && METAL_CATEGORIES.include?(category)
  end

  def metal
    category.to_s.start_with?("gold_") ? :gold : :silver
  end

  # Share of pure metal: gold by its karat (24 when not set); silver is
  # taken as pure.
  def metal_purity
    metal == :gold ? BigDecimal(gold_karat || 24) / 24 : BigDecimal(1)
  end

  # Value on a date at that day's price for the weight and purity, or nil
  # when no price can be found.
  def metal_value_on(date, currency)
    quote = Zakat::MetalPrice.per_gram(metal: metal, currency: currency, date: date)
    quote && Money.new(metal_grams.to_d * metal_purity * quote.per_gram, currency)
  end

  # Whether the metal was owned on a date; without a date it always was.
  def held_on?(date)
    metal_owned_since.nil? || date >= metal_owned_since
  end

  private
    def account_belongs_to_family
      return if account.nil? || family_id.nil?

      errors.add(:account, :invalid) unless account.family_id == family_id
    end

    def category_matches_classification
      return if account.nil? || category.blank?

      errors.add(:category, :inclusion) unless self.class.categories_for(account).include?(category)
    end
end
