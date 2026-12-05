# The user's Zakat as Sure's calculator works it out, for the assistant to
# explain. The model only narrates: every figure here comes from
# Zakat::History, the same numbers the Zakat page shows.
class Assistant::Function::GetZakat < Assistant::Function
  class << self
    def name
      "get_zakat"
    end

    def description
      <<~INSTRUCTIONS
        Use this for any question about the user's Zakat: whether it is due,
        how much, why, what is counted or left out, and what is still owed
        from past years.

        The figures come from Sure's Zakat calculator. Quote them exactly as
        returned; never compute, round or estimate a Zakat amount yourself.
        Explain the result with the returned steps and rule ids, and call
        get_zakat_rule for the Shari'ah evidence behind a rule. Do not give
        your own fatwa: where scholars differ, say so and suggest asking a
        scholar the user trusts. To change the method or record a payment,
        point the user to the Zakat page (/zakat).
      INSTRUCTIONS
    end
  end

  def call(_params = {})
    history = Zakat::History.new(family: user.family, user: user)
    result = history.current
    settings = ZakatSetting.for(user)

    {
      as_of: result.as_of.iso8601,
      status: result.status,
      currency: result.currency,
      amount_due: money(result.amount_due),
      paid_this_year: money(result.paid),
      remaining_due: money(result.remaining_due),
      due_if_paid_early: money(result.estimated_due),
      past_years_still_owed: money(history.total_owed),
      zakatable_wealth: money(result.total_assets),
      debts_deducted: money(result.total_deductions),
      net_zakatable: money(result.net_zakatable),
      nisab: nisab(result.nisab),
      method: settings.slice(:nisab_standard, :nisab_source, :debt_mode, :long_term_stocks_mode),
      counted: result.line_items.map { |item| line(item.account_name, item.zakatable, item.rule_id, kind: item.asset_kind) },
      deducted: result.deductions.map { |item| line(item.account_name || "Unpaid Zakat from past years", item.deducted, item.rule_id) },
      not_counted: result.exclusions.map { |item| { account: item.account_name, reason: item.reason, rule_id: item.rule_id } },
      steps: Zakat::Walkthrough.new(result, debt_mode: settings.debt_mode).steps
        .map { |step| { step: step.key, outcome: step.outcome, rule_ids: step.rule_ids } },
      note: "A guide, not a fatwa. Sure never moves money; payments are recorded on the Zakat page."
    }
  end

  private
    def money(value)
      value&.format
    end

    def line(account, value, rule_id, kind: nil)
      { account: account, kind: kind, amount: money(value), rule_id: rule_id }.compact
    end

    def nisab(nisab)
      return nil unless nisab

      { standard: nisab.standard, grams: nisab.grams, value: money(nisab.value), rule_id: nisab.rule_id }.compact
    end
end
