# The stored explanation and Shari'ah evidence for one Zakat rule. The rule
# id is limited to Sure's registry (Zakat::Rules), so the assistant can only
# quote evidence the team has written down, never cite one of its own.
class Assistant::Function::GetZakatRule < Assistant::Function
  class << self
    def name
      "get_zakat_rule"
    end

    def description
      <<~INSTRUCTIONS
        Use this to explain one Zakat rule returned by get_zakat (its rule_ids),
        with the Shari'ah evidence Sure stores for it.

        Quote the evidence (quote, meaning, source) exactly as returned, in
        Arabic. Never add a verse, hadith or scholar's opinion that is not in
        the result. If the user asks about a ruling that no rule covers, say
        Sure does not cover it and suggest asking a scholar they trust.
      INSTRUCTIONS
    end
  end

  def params_schema
    build_schema(
      required: [ "rule_id" ],
      properties: {
        rule_id: {
          type: "string",
          enum: Zakat::Rules::IDS.map(&:to_s),
          description: "A rule id from get_zakat"
        }
      }
    )
  end

  def call(params = {})
    rule = Zakat::Rules.find(params["rule_id"].to_s)
    return { error: "Unknown Zakat rule. Use a rule_id returned by get_zakat." } unless rule

    {
      rule_id: rule.id,
      kind: rule.kind,
      name: I18n.t("zakat.rules.#{rule.id}.name", locale: :en),
      description: I18n.t("zakat.rules.#{rule.id}.description", locale: :en, default: nil),
      evidence_ar: {
        quote: I18n.t("zakat.evidence.#{rule.id}.quote", locale: :ar, default: nil),
        meaning: I18n.t("zakat.evidence.#{rule.id}.meaning", locale: :ar, default: nil),
        source: I18n.t("zakat.evidence.#{rule.id}.source", locale: :ar, default: nil)
      }.compact
    }.compact
  end
end
