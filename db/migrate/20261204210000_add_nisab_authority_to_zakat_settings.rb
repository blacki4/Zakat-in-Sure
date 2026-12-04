class AddNisabAuthorityToZakatSettings < ActiveRecord::Migration[8.1]
  def change
    # The fatwa body whose announced nisab the user follows, when
    # nisab_source is "announced" (see Zakat::NisabAnnouncements).
    add_column :zakat_settings, :nisab_authority, :string

    remove_check_constraint :zakat_settings, "nisab_source IN ('metal_price', 'manual_amount')", name: "chk_zakat_settings_nisab_source"
    add_check_constraint :zakat_settings, "nisab_source IN ('metal_price', 'manual_amount', 'announced')", name: "chk_zakat_settings_nisab_source"
  end
end
