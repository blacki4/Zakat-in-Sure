module ZakatHelper
  def zakat_step_title(step)
    t("zakat.walkthrough.steps.#{step.key}.title")
  end

  # The step's sentence, with its money, dates, rate and metal formatted.
  # Checks (pass/fail) have one sentence per outcome.
  def zakat_step_text(step)
    suffix = step.outcome.in?(%i[pass fail]) ? "_#{step.outcome}" : ""
    t("zakat.walkthrough.steps.#{step.key}.body#{suffix}", **zakat_step_values(step))
  end

  def zakat_date_with_hijri(date)
    hijri = Zakat::HijriDate.from_gregorian(date)
    t("zakat.walkthrough.date_with_hijri",
      date: l(date, format: :long), day: hijri.day, month: t("zakat.show.hijri_months.m#{hijri.month}"), year: hijri.year)
  end

  private
    def zakat_step_values(step)
      step.values.transform_values do |value|
        case value
        when Money then format_money(value)
        when Date then zakat_date_with_hijri(value)
        when Symbol then t("zakat.show.metals.#{value}")
        when BigDecimal then number_to_percentage(value * 100, precision: 1, strip_insignificant_zeros: true)
        else value
        end
      end
    end
end
