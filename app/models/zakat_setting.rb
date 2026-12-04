# A user's Zakat preferences. Each choice maps to a position scholars differ
# on; the defaults follow the team's research notes (docs/zakat.md).
class ZakatSetting < ApplicationRecord
  NISAB_STANDARDS = %w[gold silver].freeze
  NISAB_SOURCES = %w[metal_price manual_amount announced].freeze
  DEBT_MODES = %w[due_now none].freeze
  LONG_TERM_STOCKS_MODES = %w[dividends_only full_value].freeze
  GOLD_KARATS = [ 24, 22, 21, 18 ].freeze
  REMINDER_DAYS = [ 1, 7, 30 ].freeze

  # Languages the Zakat pages are written in (config/locales/views/zakat).
  LOCALES = %w[en ar].freeze

  # Offered on the Zakat page after the family's own currencies.
  COMMON_CURRENCIES = %w[USD EUR GBP ILS JOD SAR AED KWD QAR EGP TRY].freeze

  NISAB_GOLD_GRAMS = 85
  NISAB_SILVER_GRAMS = 595

  belongs_to :family
  belongs_to :user

  normalizes :currency, with: ->(code) { code.strip.upcase.presence }
  normalizes :locale, with: ->(locale) { locale.strip.presence }

  validates :user_id, uniqueness: { scope: :family_id }
  validates :locale, inclusion: { in: LOCALES }, allow_nil: true
  validate :currency_is_known
  validates :nisab_standard, inclusion: { in: NISAB_STANDARDS }
  validates :nisab_source, inclusion: { in: NISAB_SOURCES }
  validates :debt_mode, inclusion: { in: DEBT_MODES }
  validates :long_term_stocks_mode, inclusion: { in: LONG_TERM_STOCKS_MODES }
  validates :nisab_gold_karat, inclusion: { in: GOLD_KARATS }
  validates :hijri_month, numericality: { only_integer: true, in: 1..12 }, allow_nil: true
  validates :hijri_day, numericality: { only_integer: true, in: 1..30 }, allow_nil: true
  validates :reminder_days_before, inclusion: { in: REMINDER_DAYS }, allow_nil: true
  validates :manual_nisab_amount, numericality: { greater_than: 0 }, allow_nil: true
  validates :manual_nisab_amount, :manual_nisab_currency, presence: true, if: :manual_nisab?
  validates :nisab_authority, inclusion: { in: Zakat::NisabAnnouncements::AUTHORITIES.map(&:to_s) }, if: :announced_nisab?
  validate :user_belongs_to_family

  # The settings row for a user, built (unsaved) with defaults when missing.
  def self.for(user)
    find_or_initialize_by(family_id: user.family_id, user_id: user.id)
  end

  def manual_nisab?
    nisab_source == "manual_amount"
  end

  def announced_nisab?
    nisab_source == "announced"
  end

  # One value for the "which nisab do you follow?" question: the source, or
  # "announced:<authority>" for a fatwa body's announced amount.
  def nisab_choice
    announced_nisab? ? "announced:#{nisab_authority}" : nisab_source
  end

  def nisab_choice=(value)
    source, authority = value.to_s.split(":", 2)
    self.nisab_source = source
    self.nisab_authority = source == "announced" ? authority : nil
  end

  def self.nisab_choices
    [ "metal_price", *Zakat::NisabAnnouncements::AUTHORITIES.map { |a| "announced:#{a}" }, "manual_amount" ]
  end

  # The currency the Zakat is worked out and shown in.
  def calculation_currency
    currency || family.currency
  end

  # Currencies offered on the Zakat page: the family's own, those it enabled
  # in its settings, then common ones, keeping the current choice.
  def currency_choices
    codes = [ family.currency, calculation_currency ]
    codes.concat(Array(family.enabled_currencies)) if family.custom_enabled_currencies?
    (codes + COMMON_CURRENCIES).map(&:upcase).uniq
  end

  def zakat_date_set?
    hijri_month.present? && hijri_day.present?
  end

  # The first Zakat date on or after `on`, or nil when no date is set.
  def next_zakat_date(on: Date.current)
    return nil unless zakat_date_set?

    Zakat::HijriDate.next_occurrence_after(on - 1, month: hijri_month, day: hijri_day)
  end

  # Whether a reminder email is due on `date`.
  def reminder_due_on?(date)
    return false if reminder_days_before.nil? || !zakat_date_set?

    (next_zakat_date(on: date) - date).to_i == reminder_days_before
  end

  def nisab_grams
    nisab_standard == "silver" ? NISAB_SILVER_GRAMS : NISAB_GOLD_GRAMS
  end

  # Purity used to price the nisab: silver is pure; gold follows the chosen karat.
  def nisab_purity
    nisab_standard == "silver" ? 1 : BigDecimal(nisab_gold_karat) / 24
  end

  private
    def currency_is_known
      return if currency.nil? || Money::Currency.all.key?(currency.downcase)

      errors.add(:currency, :inclusion)
    end

    def user_belongs_to_family
      return if user.nil? || family_id.nil?

      errors.add(:user, :invalid) unless user.family_id == family_id
    end
end
