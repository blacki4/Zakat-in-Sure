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

  GOLD_KARATS = ZakatSetting::GOLD_KARATS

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
  validate :account_belongs_to_family
  validate :category_matches_classification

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
