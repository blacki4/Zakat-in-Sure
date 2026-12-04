namespace :zakat do
  desc "Create or refresh the Zakat presentation family (ZAKAT_DEMO_EMAIL, ZAKAT_DEMO_PASSWORD)"
  task demo: :environment do
    result = ZakatDemo.new.call
    zakat = Zakat::Calculator.new(family: result.family, user: result.user, as_of: Date.current).call

    puts "Zakat demo ready: #{result.accounts.size} accounts, status #{zakat.status}."
    puts "Log in as #{result.user.email}"
  end
end
