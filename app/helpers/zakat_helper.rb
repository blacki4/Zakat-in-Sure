module ZakatHelper
  RTL_LANGUAGES = %w[ar fa he ur].freeze

  # Arabic reads right to left. Only the Zakat content flips; the app around
  # it keeps its own direction.
  def zakat_dir
    RTL_LANGUAGES.include?(I18n.locale.to_s.split("-").first) ? "rtl" : "ltr"
  end

  # Money in the page's script. A currency whose symbol is written in Arabic
  # (SAR, JOD, AED...) is shown by its code on English pages, and Arabic pages
  # keep the symbol, so an English page never shows "ر.س".
  def zakat_money(money)
    return nil unless money

    money = Money.new(money)
    symbol = money.currency.symbol.to_s
    return money.format if zakat_dir == "rtl" || !symbol.match?(/\p{Arabic}/)

    money.format(unit: money.currency.iso_code, format: "%u %n")
  end

  # "250 g of 21 karat gold" or "500 g of silver".
  def zakat_metal_weight(grams, karat, metal)
    grams = number_with_precision(grams, precision: 3, strip_insignificant_zeros: true, delimiter: ",")
    if karat
      t("zakat.walkthrough.weighed_gold", grams: grams, karat: karat)
    else
      t("zakat.walkthrough.weighed_silver", grams: grams, metal: t("zakat.show.metals.#{metal}"))
    end
  end

  # The languages the Zakat page can switch to from the current one.
  def zakat_other_locales
    ZakatSetting::LOCALES - [ I18n.locale.to_s ]
  end

  # "Israeli shekel (ILS)", named in the page language when we have the name.
  def zakat_currency_label(code)
    name = t("zakat.currencies.#{code}", default: Money::Currency.new(code).name)
    "#{name} (#{code})"
  end

  def zakat_currency_options(setting)
    setting.currency_choices.map { |code| [ zakat_currency_label(code), code ] }
  end

  # The one sentence under the answer on the Zakat page.
  def zakat_summary(result)
    case result.status
    when :due
      t("zakat.show.summary.due", rate: zakat_percentage(result.rate), net: zakat_money(result.net_zakatable))
    when :below_nisab
      t("zakat.show.summary.below_nisab", net: zakat_money(result.net_zakatable), nisab: zakat_money(result.nisab.value))
    when :hawl_incomplete
      t("zakat.show.summary.hawl_incomplete", nisab: zakat_money(result.nisab.value))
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

  # The rows listed under a step, as [name, detail or nil, amount or nil]:
  # accounts, or the exchange rate for each currency.
  def zakat_step_rows(step, walkthrough, result)
    case step.key
    when :converted
      result.fx_rates.map do |code, rate|
        [ zakat_currency_label(code), nil, t("zakat.walkthrough.fx_rate", from: code, to: result.currency,
                                             rate: number_with_precision(rate, precision: 4, strip_insignificant_zeros: true)) ]
      end
    when :counted
      walkthrough.counted_items.map do |item|
        detail = zakat_rule_name(item.rule_id)
        detail = "#{zakat_metal_weight(item.quantity_grams, item.karat, item.asset_kind)} · #{detail}" if item.quantity_grams
        [ item.account_name, detail, zakat_money(item.zakatable) ]
      end
    when :excluded
      result.exclusions.map { |exclusion| [ exclusion.account_name, t("zakat.exclusion_reasons.#{exclusion.reason}"), nil ] } +
        walkthrough.uncounted_items.map { |item| [ item.account_name, zakat_rule_name(item.rule_id), nil ] }
    when :debts
      result.deductions.map do |deduction|
        name = deduction.account_name || t("zakat.walkthrough.past_zakat")
        [ name, zakat_rule_name(deduction.rule_id), zakat_money(-deduction.deducted) ]
      end
    else
      []
    end
  end

  def zakat_step_rows_title(step, count)
    t(step.key == :converted ? "zakat.walkthrough.show_rates" : "zakat.walkthrough.show_accounts", count: count)
  end

  def zakat_date_with_hijri(date)
    hijri = Zakat::HijriDate.from_gregorian(date)
    t("zakat.walkthrough.date_with_hijri",
      date: l(date, format: :long), day: hijri.day, month: t("zakat.show.hijri_months.m#{hijri.month}"), year: hijri.year)
  end

  def zakat_payment_recipient(payment)
    payment.recipient_name.presence || t("zakat_payments.recipient_kinds.#{payment.recipient_kind}")
  end

  # The Zakat year a payment counts for: this lunar year, or a past Hijri year.
  def zakat_payment_year(payment)
    if payment.applies_on > Date.current - Zakat::Calculator::LUNAR_YEAR_DAYS
      t("zakat.show.payment_for_this_year")
    else
      t("zakat.show.payment_for_year", year: Zakat::HijriDate.from_gregorian(payment.applies_on).year)
    end
  end

  # Label and hint for one answer to "which nisab do you follow?".
  def zakat_nisab_choice_label(choice)
    source, authority = choice.split(":", 2)
    return t("zakat_settings.edit.nisab_choices.#{source}.label") unless authority

    t("zakat_settings.edit.nisab_choices.announced.label",
      authority: t("zakat.authorities.#{authority}"), amount: zakat_money(Zakat::NisabAnnouncements.latest(authority).money))
  end

  # Names of the accounts left out of the result for a reason.
  def zakat_left_out(result, reason)
    result.exclusions.select { |exclusion| exclusion.reason == reason }.map(&:account_name).compact.uniq
  end

  # Currencies with no exchange rate, each offered as the page currency.
  def zakat_missing_currencies(result)
    ids = result.exclusions.select { |exclusion| exclusion.reason == :no_exchange_rate }.map(&:account_id)
    Current.family.accounts.where(id: ids).distinct.pluck(:currency) - [ result.currency ]
  end

  # The choices behind the answer, shown beside it so one scholarly view is
  # never mistaken for the only one.
  def zakat_method_items(settings)
    nisab = if settings.manual_nisab? || settings.announced_nisab?
      zakat_nisab_choice_label(settings.nisab_choice)
    else
      t("zakat_settings.edit.nisab_standards.#{settings.nisab_standard}")
    end

    [
      "#{t('zakat_settings.edit.nisab')}: #{nisab}",
      t("zakat_settings.edit.debt_modes.#{settings.debt_mode}"),
      "#{t('zakat_settings.edit.long_term_stocks_mode')}: " \
        "#{t("zakat_settings.edit.long_term_stocks_modes.#{settings.long_term_stocks_mode}")}"
    ]
  end

  def zakat_nisab_choice_hint(choice)
    source, authority = choice.split(":", 2)
    return t("zakat_settings.edit.nisab_choices.#{source}.hint") unless authority

    announcement = Zakat::NisabAnnouncements.latest(authority)
    t("zakat_settings.edit.nisab_choices.announced.hint", year: announcement.hijri_year, date: l(announcement.announced_on, format: :long))
  end

  def zakat_percentage(rate)
    number_to_percentage(rate * 100, precision: 1, strip_insignificant_zeros: true)
  end

  private
    def zakat_rule_name(rule_id)
      t("zakat.rules.#{rule_id}.name")
    end

    def zakat_step_values(step)
      step.values.to_h do |key, value|
        formatted = case value
        when Money then zakat_money(value)
        when Date then zakat_date_with_hijri(value)
        when Symbol then key == :authority ? t("zakat.authorities.#{value}") : t("zakat.show.metals.#{value}")
        when BigDecimal then zakat_percentage(value)
        else key == :currency ? zakat_currency_label(value) : value
        end
        [ key, formatted ]
      end
    end
end
