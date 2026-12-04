# Nisab amounts announced by local fatwa bodies. They publish once a year,
# shortly before Ramadan, with no machine-readable source, so the figures are
# curated here with their source and must be added each year. A date uses the
# latest announcement made on or before it, so the lunar-year check compares
# with last year's figure, as the councils' own rule does.
module Zakat
  module NisabAnnouncements
    Announcement = Data.define(:authority, :hijri_year, :amount, :currency, :announced_on, :source_url) do
      def money
        Money.new(amount, currency)
      end
    end

    ALL = [
      Announcement.new(authority: :fatwa_council_48, hijri_year: 1446, amount: 26_000, currency: "ILS",
                       announced_on: Date.new(2025, 2, 22), source_url: "https://yaffa48.com/site/post/68897"),
      Announcement.new(authority: :fatwa_council_48, hijri_year: 1447, amount: 32_000, currency: "ILS",
                       announced_on: Date.new(2026, 2, 12), source_url: "https://yaffa48.com/site/post/75947"),
      Announcement.new(authority: :dar_al_ifta_jerusalem, hijri_year: 1446, amount: 5_600, currency: "JOD",
                       announced_on: Date.new(2025, 3, 5), source_url: "https://www.aliqtisadi.ps/ar/Article/103298/"),
      Announcement.new(authority: :dar_al_ifta_jerusalem, hijri_year: 1447, amount: 7_000, currency: "JOD",
                       announced_on: Date.new(2026, 2, 14), source_url: "https://www.raya.ps/news/1211766.html")
    ].freeze

    AUTHORITIES = ALL.map(&:authority).uniq.freeze

    # The authority's latest announcement on or before the date, or nil.
    def self.for(authority, on:)
      ALL.select { |a| a.authority == authority.to_sym && a.announced_on <= on }.max_by(&:announced_on)
    end

    def self.latest(authority)
      self.for(authority, on: Date.current)
    end
  end
end
