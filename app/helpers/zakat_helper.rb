module ZakatHelper
  # The one sentence under the answer on the Zakat page.
  def zakat_summary(result)
    case result.status
    when :due
      t("zakat.show.summary.due", rate: zakat_percentage(result.rate), net: format_money(result.net_zakatable))
    when :below_nisab
      t("zakat.show.summary.below_nisab", net: format_money(result.net_zakatable), nisab: format_money(result.nisab.value))
    when :hawl_incomplete
      t("zakat.show.summary.hawl_incomplete", nisab: format_money(result.nisab.value))
    else
      t("zakat.show.summary.needs_input")
    end
  end

  def zakat_step_title(step)
    t("zakat.walkthrough.steps.#{step.key}.title")
  end

  # The step's sentence, with its money, dates, rate and metal formatted.
  # Checks (pass/fail) have one sentence per outcome.
  def zakat_step_text(step)
    suffix = step.outcome.in?(%i[pass fail]) ? "_#{step.outcome}" : ""
    t("zakat.walkthrough.steps.#{step.key}.body#{suffix}", **zakat_step_values(step))
  end

  # The accounts listed under a step, as [name, detail, amount or nil].
  def zakat_step_rows(step, walkthrough, result)
    case step.key
    when :counted
      walkthrough.counted_items.map { |item| [ item.account_name, zakat_rule_name(item.rule_id), format_money(item.zakatable) ] }
    when :excluded
      result.exclusions.map { |exclusion| [ exclusion.account_name, t("zakat.exclusion_reasons.#{exclusion.reason}"), nil ] } +
        walkthrough.uncounted_items.map { |item| [ item.account_name, zakat_rule_name(item.rule_id), nil ] }
    when :debts
      result.deductions.map { |deduction| [ deduction.account_name, zakat_rule_name(deduction.rule_id), format_money(-deduction.deducted) ] }
    else
      []
    end
  end

  def zakat_date_with_hijri(date)
    hijri = Zakat::HijriDate.from_gregorian(date)
    t("zakat.walkthrough.date_with_hijri",
      date: l(date, format: :long), day: hijri.day, month: t("zakat.show.hijri_months.m#{hijri.month}"), year: hijri.year)
  end

  def zakat_payment_recipient(payment)
    payment.recipient_name.presence || t("zakat_payments.recipient_kinds.#{payment.recipient_kind}")
  end

  def zakat_percentage(rate)
    number_to_percentage(rate * 100, precision: 1, strip_insignificant_zeros: true)
  end

  private
    def zakat_rule_name(rule_id)
      t("zakat.rules.#{rule_id}.name")
    end

    def zakat_step_values(step)
      step.values.transform_values do |value|
        case value
        when Money then format_money(value)
        when Date then zakat_date_with_hijri(value)
        when Symbol then t("zakat.show.metals.#{value}")
        when BigDecimal then zakat_percentage(value)
        else value
        end
      end
    end
end
