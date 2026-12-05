# Turns a Zakat::Result into the short, ordered steps the page shows under
# "See how we worked it out": the exchange rates used, what was counted, what
# was left out, debts, the nisab check, the lunar-year check and the amount.
# Each step names the rules it applied so the page can show their evidence
# next to it.
#
# It only reads the result; it never recalculates anything.
module Zakat
  class Walkthrough
    # outcome: :info (a figure), :pass or :fail (a check)
    Step = Data.define(:key, :outcome, :values, :rule_ids)

    def initialize(result, debt_mode:)
      @result = result
      @debt_mode = debt_mode
    end

    def steps
      [ converted_step, counted_step, excluded_step, debts_step, nisab_step, hawl_step, amount_step, paid_step ].compact
    end

    # Lines that add to the total, largest first.
    def counted_items
      @counted_items ||= result.line_items.select { |item| item.zakatable.amount.positive? }
        .sort_by { |item| -item.zakatable.amount }
    end

    # Lines with value that the rule leaves out, such as long-term shares
    # when only their dividends count. Shown with what was left out.
    def uncounted_items
      @uncounted_items ||= result.line_items.select { |item| item.zakatable.amount.zero? && item.converted.amount.positive? }
    end

    # Lines with a zero or negative balance, listed only as a count.
    def empty_item_count
      result.line_items.size - counted_items.size - uncounted_items.size
    end

    private
      attr_reader :result, :debt_mode

      # Only when some account is in another currency. The page lists each
      # rate under this step.
      def converted_step
        return nil if result.fx_rates.empty?

        Step.new(key: :converted, outcome: :info, values: { currency: result.currency, date: result.as_of },
                 rule_ids: [ :currencies_converted_on_zakat_date ])
      end

      def counted_step
        rule_ids = counted_items.map(&:rule_id).uniq + [ :combine_assets_for_nisab ]

        Step.new(key: :counted, outcome: :info, values: { total: result.total_assets }, rule_ids: rule_ids)
      end

      def excluded_step
        left_out = result.exclusions + uncounted_items
        return nil if left_out.empty?

        Step.new(key: :excluded, outcome: :info, values: { count: left_out.size },
                 rule_ids: left_out.map(&:rule_id).uniq)
      end

      def debts_step
        key = if debt_mode == "none" then :debts_off
        elsif result.deductions.empty? then :debts_none
        else :debts
        end

        rule_ids = result.deductions.map(&:rule_id).uniq.presence || [ :debt_due_now ]
        Step.new(key: key, outcome: :info, values: { total: result.total_deductions }, rule_ids: rule_ids)
      end

      def nisab_step
        nisab = result.nisab
        return Step.new(key: :nisab_unknown, outcome: :fail, values: {}, rule_ids: []) if nisab.nil?

        Step.new(
          key: nisab_step_key(nisab),
          outcome: result.net_zakatable >= nisab.value ? :pass : :fail,
          values: { net: result.net_zakatable, nisab: nisab.value, grams: nisab.grams,
                    metal: (nisab.standard if nisab.grams),
                    authority: nisab.announcement&.authority, year: nisab.announcement&.hijri_year }.compact,
          rule_ids: [ nisab.rule_id ]
        )
      end

      def nisab_step_key(nisab)
        if nisab.announcement then :nisab_announced
        elsif nisab.grams then :nisab
        else :nisab_fixed
        end
      end

      # Only reached once the nisab is met today.
      def hawl_step
        return nil unless result.status.in?(%i[due hawl_incomplete])

        Step.new(
          key: :hawl,
          outcome: result.status == :due ? :pass : :fail,
          values: { date: result.as_of - Calculator::LUNAR_YEAR_DAYS },
          rule_ids: [ :hawl_one_lunar_year ]
        )
      end

      def amount_step
        return nil unless result.due?

        Step.new(key: :amount, outcome: :info,
                 values: { net: result.net_zakatable, rate: result.rate, amount: result.amount_due },
                 rule_ids: [ :rate_2_5_percent ])
      end

      # Payments already made this lunar year, early ones included.
      def paid_step
        return nil unless result.due? && result.paid.positive?

        Step.new(key: :paid, outcome: :info, values: { paid: result.paid, remaining: result.remaining_due },
                 rule_ids: %i[payments_credited early_payment_allowed])
      end
  end
end
