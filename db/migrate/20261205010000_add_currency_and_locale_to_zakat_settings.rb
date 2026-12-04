class AddCurrencyAndLocaleToZakatSettings < ActiveRecord::Migration[8.1]
  def change
    # The currency the Zakat is worked out and shown in, and the language of
    # the Zakat pages and reminder emails. Both are chosen on the Zakat page;
    # nil follows the family currency and the app language. The model checks
    # the values, so adding a currency or a language needs no migration.
    add_column :zakat_settings, :currency, :string
    add_column :zakat_settings, :locale, :string
  end
end
