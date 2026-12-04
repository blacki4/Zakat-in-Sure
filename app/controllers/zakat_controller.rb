class ZakatController < ApplicationController
  def show
    # Sample data until Zakat::Calculator is merged in from Track A.
    @result = Zakat::SampleResult.build(currency: Current.family.primary_currency_code, as_of: Date.current)
    @sample = true
    @hijri_zakat_date = Zakat::HijriDate.from_gregorian(@result.zakat_date) if @result.zakat_date

    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]
  end
end
