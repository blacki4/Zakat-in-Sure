# Zakat a user has paid, recorded after the fact. Sure does not move money:
# the user pays by bank transfer, card (on the recipient's own site) or cash,
# then records it here. Payments made in the lunar year before a Zakat date,
# including ones made early (ta'jil), are credited against what is due then.
class ZakatPayment < ApplicationRecord
  include Monetizable

  RECIPIENT_KINDS = %w[person organization].freeze
  PAYMENT_METHODS = %w[bank_transfer card cash].freeze

  # The eight groups Zakat may be given to, in the order of at-Tawbah 9:60.
  ELIGIBLE_RECIPIENTS = %w[
    poor needy collectors reconciled captives debtors cause_of_god travellers
  ].freeze

  belongs_to :family
  belongs_to :user
  belongs_to :account, optional: true
  belongs_to :entry, optional: true

  monetize :amount

  before_validation { self.applies_on ||= paid_on }

  validates :amount, numericality: { greater_than: 0 }
  validates :currency, :paid_on, :applies_on, presence: true
  validates :recipient_kind, inclusion: { in: RECIPIENT_KINDS }
  validates :payment_method, inclusion: { in: PAYMENT_METHODS }
  validates :recipient_name, length: { maximum: 120 }
  validate :paid_on_not_in_future
  validate :user_and_account_in_family
  validate :currency_matches_account, if: :account

  scope :for_user, ->(user) { where(user: user) }
  scope :newest_first, -> { order(paid_on: :desc, created_at: :desc) }

  # Payments credited to the Zakat due on `date`: those that apply to the
  # lunar year ending on it.
  scope :credited_on, ->(date) { where(applies_on: (date - Zakat::Calculator::LUNAR_YEAR_DAYS + 1)..date) }

  # Adds the payment to the paying account's transactions, so the balance,
  # and with it the Zakat figure, reflects the money that left.
  def record_transaction!
    return if account.nil? || entry.present?

    transaction do
      created = account.entries.create!(
        name: I18n.t("zakat_payments.entry_name", recipient: recipient_name.presence || I18n.t("zakat_payments.recipient_kinds.#{recipient_kind}")),
        date: paid_on, amount: amount, currency: currency, entryable: Transaction.new
      )
      update!(entry: created)
    end
    entry.sync_account_later
  end

  # Removes the payment and the transaction it added, if any.
  def destroy_with_entry!
    recorded = entry
    transaction do
      destroy!
      recorded&.destroy!
    end
    recorded&.sync_account_later
  end

  private
    def paid_on_not_in_future
      errors.add(:paid_on, :in_future) if paid_on.present? && paid_on > Date.current
      errors.add(:applies_on, :in_future) if applies_on.present? && applies_on > Date.current
    end

    def user_and_account_in_family
      errors.add(:user, :invalid) if user && family_id && user.family_id != family_id
      errors.add(:account, :invalid) if account && family_id && account.family_id != family_id
    end

    def currency_matches_account
      errors.add(:currency, :invalid) unless currency == account.currency
    end
end
