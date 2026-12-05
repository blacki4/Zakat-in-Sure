# Zakat

Sure works out a user's Zakat from the balances it already keeps. The page is
at `/zakat`. It shows whether Zakat is due, how much, the nisab used, and how
every account was treated, with the rule behind each line. Nothing is stored
except the user's settings and per-account categories, so the figure always
reflects the latest balances, including edits to past months.

The rulings follow the Hanbali school, as summarised in the team's research
notes (Sarah and Deema, "Zakat calculator for Muslims inside Palestine").
Where scholars differ, the user chooses in **Zakat settings**. This is a
calculation aid, not a fatwa.

## How the calculation works

1. **Which accounts.** Each user sees only the accounts they own or that are
   shared with them and included in their finances. Another family member's
   private accounts never count.
2. **The Zakat date.** Balances are read on the date the calculation is run.
   The user also sets a yearly Hijri day (for example 1 Ramadan) in settings;
   the page shows the next Gregorian date it falls on.
3. **Each account counts by its category.** A category is chosen per account
   on the **Zakat accounts** page. Without a choice, the account type decides
   (see [Default categories](#default-categories)).
4. **Currencies.** Every balance is converted at the exchange rate on the
   Zakat date into the currency chosen on the page (the family currency by
   default; see [Currency and language](#currency-and-language)). An account
   with no rate is left out and the page warns about it.
5. **Debts.** Debts due now are subtracted when the debt setting is on. Debts
   due later are not.
6. **Nisab.** Net wealth is compared with the nisab: the value of 85 g of gold
   or 595 g of silver at that day's price, or a fixed amount the user enters.
7. **Hawl.** Zakat is due when net wealth reaches the nisab on the Zakat date
   and had also reached it 354 days (one lunar year) earlier.
8. **Amount.** 2.5% of net zakatable wealth.

The page also shows a month-by-month estimate for the last twelve month ends,
treating each as if it were the Zakat date, without the hawl check.

## How the page explains it

The page is written for people who are not finance or fiqh experts. It leads
with one plain answer ("You need to pay Zakat", the amount and one sentence),
then the nisab and the next Zakat date. Everything else is one click away:

- **See how we worked it out** lists numbered steps built by
  `Zakat::Walkthrough` from the result, without recalculating: the exchange
  rate used for each other currency, what counts, what is left out, debts due
  now, the nisab check, the lunar-year check and the amount. Checks show a pass or fail mark. Each step can list its accounts
  and, under **Why?**, the evidence for the rules it applied: the Qur'an verse
  or hadith in Arabic where there is one, its meaning, and the source. The
  evidence text lives in `zakat.evidence.<rule_id>` in both locales, and a
  test fails if any rule lacks it.
- **Month by month (estimate)** loads the monthly table on demand.
- **Settings** asks one question up front (the Hijri Zakat date) and keeps the
  points scholars differ on under **Advanced options**.

Code: `Zakat::Calculator` (calculation), `Zakat::Result` (what the page reads),
`Zakat::Rules` (rule ids), `Zakat::MetalPrice` (gold and silver prices),
`Zakat::HijriDate` (calendar), `ZakatSetting`, `ZakatAccountRule`.

## Paying Zakat and paying early (ta'jil)

Saving a payment only records that the user paid: Sure moves no money. The
payment is taken off what is owed for the year it applies to, and can also be
added to the paying account's transactions. A payment cannot be edited; the
user deletes it (which also removes its transaction) and saves it again.

**Pay Zakat** (`/zakat/payments/new`, `ZakatPaymentsController`) lists who may
receive Zakat (the eight groups of at-Tawbah 9:60) and asks three plain
questions: who receives it (someone the user knows, or a Zakat
organization, with a link that opens a map search for nearby Zakat committees
using the browser's location), how it is paid (bank transfer, card on the
organization's own site, cash), and how much and when. **Sure moves no
money.** The user pays through their bank, card or by hand and records the
payment (`ZakatPayment`). It can also be added to the paying account's
transactions, so balances, and the Zakat figure, reflect the money that left.

Payments made in the lunar year that ends on the Zakat date are credited
against what is due (`Result#paid`, `#remaining_due`, `#fully_paid?`), and the
walkthrough shows them as a final step.

**Paying early.** In the Hanbali school Zakat may be paid before the lunar year
completes once the full nisab is owned (Ibn Qudama, al-Mughni, Kitab al-Zakat:
«متى وجد سبب وجوب الزكاة، وهو النصاب الكامل، جاز تقديم الزكاة»), based on the
hadith of al-Abbas, who asked to pay early and was allowed (Sunan Abi Dawud
1624, al-Tirmidhi 678, from Ali). So when wealth has reached the nisab but the
year is not complete, the page offers to pay early with an estimate on today's
wealth (`Result#estimated_due`); an early payment is credited when Zakat falls
due. Below the nisab early payment is not offered, since it would not count as
Zakat. Per al-Mughni, if wealth then falls below the nisab by more than what
was paid early, the payment does not count as Zakat; Sure does not track this
case and says so here.

## Nisab announced by local fatwa bodies

Settings ask "which nisab do you follow?": today's gold price, the amount
announced by the Islamic Council for Fatwa (inside the 1948 areas) or by Dar
al-Ifta in Jerusalem, or an amount the user enters. These bodies publish once
a year before Ramadan with no machine-readable source, so the figures are
curated with their source in `Zakat::NisabAnnouncements` and must be added each
year:

| Body | 1446 AH | 1447 AH |
| --- | --- | --- |
| Islamic Council for Fatwa (48) | 26,000 ILS ([22 Feb 2025](https://yaffa48.com/site/post/68897)) | 32,000 ILS ([12 Feb 2026](https://yaffa48.com/site/post/75947)) |
| Dar al-Ifta, Jerusalem | 5,600 JOD ([5 Mar 2025](https://www.aliqtisadi.ps/ar/Article/103298/)) | 7,000 JOD ([14 Feb 2026](https://www.raya.ps/news/1211766.html)) |

A date uses the latest announcement made by then, so the lunar-year check
compares with last year's figure and the Zakat date with this year's, as the
council's own rule does (26,000 last Ramadan and 32,000 now).

## Previous years

`Zakat::History` works out the Zakat on every past Zakat date since the
user's balance history begins (up to 30 years), using the yearly Hijri date,
or lunar years back when none is set. Each year is checked on its own: the
nisab on its Zakat date and one lunar year before (its hawl), less payments
recorded for that year. The page lists what is still owed with a **Pay**
button per year, and the main page warns when anything is owed.

Unpaid Zakat stays owed: al-Mawsu'a al-Fiqhiyya reports the four schools
agree it must be paid for every past year, as do Ibn Baz's fatwa and Egypt's
Dar al-Ifta. Years are worked out oldest first, and Zakat still unpaid from
earlier years is a debt taken off each later year's wealth, including this
year's, before the nisab check (rule `past_zakat_deducted`). This follows the
Hanbali school as Ibn Qudamah's al-Mughni gives Imam Ahmad's text: "عزل قدر
فرض الحول الأول وعليه زكاة ما بقي" (set aside the first year's due, then pay
Zakat on the rest), with debt reducing Zakat on cash and trade goods
("الدين يمنع وجوب الزكاة في الأموال الباطنة رواية واحدة"). With exactly the
nisab and two unpaid years, only one year's Zakat is due. Another narration
in the school treats Zakat as owed by the person only, without reducing later
years; Sure follows Ahmad's stated text. It applies when debts are deducted (the
default debt setting). A payment's `applies_on` date decides which year it
counts for, so a late payment for an earlier year is credited to that year
only. A later year deducts what an earlier year still owed on the later
year's own Zakat date, so paying an old year late lowers what is owed by
exactly that payment and does not raise the years after it.

## Gold and silver by weight

When gold or silver is added as an **Other Asset**, the form asks for Zakat
right away: which metal, whether it is worn as jewelry (adornment, not
counted) or kept for trade or savings (counted), its weight and, for gold,
its karat (`ZakatAccountRule.for_new_metal`). The opening balance date is
taken as the date it was acquired. On the **Zakat accounts** page, any gold
or silver account can be given its
weight in grams (and, for gold, its karat), plus the date it was acquired.
Such an account is then valued on every date Sure works out, at that day's
price for its weight and purity (`ZakatAccountRule#metal_value_on`), instead
of by its balance in Sure. This follows the rule that stored gold and silver
count at their market value on the Zakat date. Gold purity is its karat over
24; silver is taken as pure. Before the acquisition date the metal was not
owned, so it does not count, which also decides its hawl. Jewelry for
personal use stays exempt whatever its weight. With no price for a date, the
account is left out and the page warns about it.

## Printable statement

**Print** on the Zakat page opens `/zakat/statement` in a new tab with Sure's
print layout, and the browser offers to print it or save it as a PDF. It
holds the answer, the paid and remaining amounts, the nisab, every step of
the explanation with its accounts and exchange rates, previous years with
Zakat due, this year's payments, and the Arabic evidence for every rule used.
It follows the language and currency chosen for the Zakat pages.

## Method line

Under the answer, the page states the choices it was worked out with (nisab,
debts, long-term stocks), says scholars differ on them, and links to the
settings. It also says the page is a guide, not a fatwa, and that Sure never
moves money.

## Zakat al-Fitr

**Zakat al-Fitr** on the Zakat page opens `/zakat/fitr`. It asks how many
people the user pays for (starting from the number of family members) and,
optionally, the money value of one sa' per person. It shows the food to give,
one sa' (about 2.5 kg, `Zakat::Fitr::SA_KG`) of the local staple per person,
and, when a value is entered, that value times the people. Giving food is the
view of most scholars; the Hanafi school allows paying its value, which local
fatwa bodies announce each year, so Sure does not guess that amount. The page
also says it must be given before the Eid prayer, and shows the hadith of Ibn
Umar (Sahih al-Bukhari 1503) in Arabic. Nothing is stored and no account is
read; the answers stay in the page's address.

## When something fails

Every failure says what happened, that the user's data is safe, and what to
do next, in the page language (`zakat/_problem.html.erb`).

| What fails | What the user sees | How |
| --- | --- | --- |
| Gold/silver price service down or slow | The nisab uses the last known price of the past month, with a note naming its date and **Try again** | `Zakat::MetalPrice`: after a failed request it stops asking for a minute (`OUTAGE_PAUSE`), so a page never waits on it repeatedly; `STALE_DAYS` fallback; `Result::Nisab#stale` |
| No price at all | "We couldn't get today's gold price": **Try again** or **Choose another nisab** (announced or manual) | `zakat/_warnings.html.erb`; `?retry=1` clears the pause (`ZakatController#retry_price_services`) |
| Weighed gold with no price | The accounts left out are named, with **Try again** | `no_metal_price` exclusions |
| Exchange rate missing | The accounts left out are named, with **Try again** and **Show Zakat in JOD** (one button per missing currency) | `no_exchange_rate` exclusions, `zakat_missing_currencies` |
| "Previous years" or the monthly table slow | "Still working…" after 8 seconds | `zakat_frame_controller.js` |
| Those sections fail (offline, dropped connection, gateway error) | A retry card inside the section; **Try again** reloads only that section | `turbo:fetch-request-error`, `turbo:frame-missing` |
| Unexpected server error on a Zakat page | A calm page (or a card inside the section) saying nothing was changed, **Try again**, and a short reference code; the error is logged and sent to Sentry | `ZakatErrorRecovery` (not found and bad requests pass through) |
| Payment saved but its account transaction fails | The payment is kept and the user is told to add the transaction themselves | `ZakatPaymentsController#record_transaction_or_warn` |
| Double click on Save | The button is disabled while saving | Sure's form builder (`turbo_submits_with`) |

## Performance

All the calculations of one History share a `Zakat::Inputs`: the accounts,
category rules and settings are read once, one query reads the balances for
every Zakat date and the start of its hawl (an index probe per account and
date), and exchange rates and nisab values are looked up once per date. For
the demo user (16 past years, 30 accounts) this cut a History from 307
queries to 60. With development query logging on, which is how Codespaces run,
the median time dropped from about 290 ms to about 70 ms. Nothing is cached
across requests, so the figure still reflects every add, edit, delete or
import straight away.

The first look at years of history in a new currency needs that currency's
exchange rate and gold price for every past Zakat date, one lookup each (a
single request for the whole range is slower: the price service takes 15 to
25 seconds to answer it). So the first visit of the day to the Zakat page
queues `ZakatPrefetchJob` for every other currency the page offers. The jobs
store those prices in the background, and switching currency then only reads
the database (about 0.2 s for 16 years of history).

## Reminders

The page counts down to the next Zakat date. Users can ask for an email 1, 7
or 30 days before it; `ZakatReminderJob` runs daily (`config/schedule.yml`) and
`ZakatMailer#reminder` sends the date and today's figure in the language
chosen for the Zakat pages, else the user's own.

## Currency and language

Two switches sit on the Zakat page itself. `ZakatPreferencesController` keeps
them per user in `ZakatSetting` (`currency`, `locale`), so they also apply on
the next visit and in reminder emails.

- **Show amounts in** recalculates everything in the chosen currency. Each
  balance, debt and payment is converted at its own date's rate, the metal
  nisab is priced in that currency, and an announced or fixed nisab is
  converted. The list offers the family currency, the currencies the family
  enabled in its settings, then common ones for the region (USD, EUR, GBP, ILS,
  JOD, SAR, AED, KWD, QAR, EGP, TRY); any ISO 4217 code is accepted. Payments
  are recorded in that currency, and **Paid from** lists the accounts held in
  it. **See how we worked it out** then starts with the rate used for each
  currency, for example "1 USD = 0.709 JOD". On English pages a currency
  whose symbol is written in Arabic (SAR, JOD, AED...) is shown by its code
  ("SAR 1,000.00"); Arabic pages keep the symbol (`ZakatHelper#zakat_money`). Rates come from Sure's own
  exchange-rate provider; Frankfurter (the keyless default) covers ILS and JOD.
- **العربية / English** switches the Zakat pages and reminder emails between
  English and Arabic without changing the language of the rest of Sure
  (`ZakatLocale`, included in the Zakat controllers). Arabic pages read right
  to left. Only the Zakat content is flipped (`dir="rtl"` on its container),
  because Sure's own layout is not built for right to left. A `?locale=`
  parameter still wins, as elsewhere in Sure. A test fails if any English
  Zakat string lacks an Arabic translation.

To add a language, copy `config/locales/views/zakat/en.yml` to
`<locale>.yml`, translate it, and add the code to `ZakatSetting::LOCALES`;
the switch then offers it. Right-to-left languages (Arabic, Persian, Hebrew,
Urdu) are flipped by `ZakatHelper#zakat_dir`.

## Rules and sources

Every line on the page cites one of these rule ids. Display names and
descriptions are in `config/locales/views/zakat/{en,ar}.yml`.

### Obligation, rate and conditions

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `rate_2_5_percent` | Zakat is 2.5% (a quarter of a tenth) of net zakatable wealth. | Obligation: Qur'an al-Baqarah 2:43, 2:110; at-Tawbah 9:71. Rate: team notes on cash and gold ("ربع العشر", no disagreement). Sunan Abi Dawud 1573 (Ali: half a dinar on twenty dinars after a year).* |
| `hawl_one_lunar_year` | Due only if net wealth was at or above the nisab on the Zakat date and 354 days earlier. | Hawl is a Hijri year of 354 days, starting when wealth reaches the nisab. Sunan al-Tirmidhi 631, from Ibn Umar: no Zakat on acquired wealth until a year passes over it. |
| `combine_assets_for_nisab` | All counted assets (cash, gold, silver, trade goods, receivables) are added together before comparing with the nisab. | Islamic Fiqh Council of the Muslim World League, resolution 6 (p. 101); Council of Senior Scholars, Saudi Arabia (1/88); Permanent Committee fatwas, 2nd collection (8/324); al-Mawsu'a al-Fiqhiyya (23/269, citing Ibn Qudama: no known disagreement); Ibn Baz, Majmu' Fatawa. |
| `currencies_converted_on_zakat_date` | Accounts in other currencies are converted at the rate on the Zakat date and combined as one sum. | Team notes (PAL-Scholar): paper currencies are one kind of money and are combined; take one Zakat date and convert at that day's rate. |

\* Sunan Abi Dawud 1573 is the classical text for the rate and both nisabs.
It was added during review and is not in the team notes; Sarah and Deema
should confirm the citation before the demo.

### Nisab

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `nisab_gold_85g` | Nisab is the value of 85 g of gold (20 dinars/mithqal) at the chosen purity. | Team notes on gold: 20 dinars = 85 g. Nisab of paper money equals 20 mithqal of gold or 140 mithqal of silver at the time Zakat is due. Sunan Abi Dawud 1573 (Ali: nothing is due on gold below twenty dinars).* |
| `nisab_silver_595g` | Nisab is the value of 595 g of pure silver. | Sheikh Hasan al-Yaddak, fatwa secretary (أمين الفتوى), as cited in the team notes: silver nisab is 595 g of pure silver (1000 fineness). Sunan Abi Dawud 1573 (Ali: five dirhams on two hundred dirhams).* |
| `nisab_announced` | Nisab is the amount the chosen fatwa body announced, converted to the family currency. | The announcements above. |
| `nisab_manual_amount` | Nisab is a fixed amount the user enters, for example one announced by a fatwa council. | User's choice; no ruling implied. |

### Counted (assets)

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `cash_full` | Cash and bank balances count in full. | Team notes: Zakat is due on gold, silver and the paper money people use today. |
| `gold_stored_market_value` | Gold kept as savings or investment counts at market value. | Team notes on gold: Zakat is due on gold that is traded or saved; no disagreement on this. |
| `silver_stored_market_value` | Silver kept as savings (for example bars) counts at market value. | Sheikh Hasan al-Yaddak (team notes): silver kept for saving, such as bars, is zakatable. |
| `stocks_trade_full` | Stocks held to trade count at full market value. | Islamic Fiqh Academy (OIC) and Saudi Council of Senior Scholars: shares bought to trade are trade goods, valued at market price on the Zakat date. |
| `stocks_long_term_dividends` | Default. Long-term shares themselves are not counted; their dividends count as cash where they are paid. | Same sources: shares held for their yield are treated like rented property (mustaghallat); no Zakat on the share itself, only on the yield once a year passes. |
| `stocks_long_term_full_value` | Optional setting. Long-term shares count at full market value. | User's choice, for those who follow the opinion that shares are zakatable in full (for example when the company's assets are trade goods). |
| `crypto_market_value` | Crypto counts at market value on the Zakat date. | **Not covered in the team notes.** Treated like cash or trade goods; needs a source. |
| `receivable_collectible` | Money owed to the user that is expected back counts every year, as if held. | IslamQA (summary of the preferred view): a debt likely to be repaid is zakatable yearly even before it is received; payment may be delayed until it is received. |
| `trade_goods_market_value` | Goods held for sale count at current market value on the Zakat date, not at cost. | Sunan Abi Dawud 1562 (Samura ibn Jundab: the Prophet ﷺ told us to pay Sadaqa on what we prepare for sale); Ibn Qudama, al-Mughni (Zakat on trade goods); AAOIFI Shari'ah Standard 35 (Zakah). |

### Deducted (debts)

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `past_zakat_deducted` | Zakat still unpaid from earlier years is deducted from a later year's wealth like a debt due now. | Ibn Qudamah, al-Mughni, Kitab al-Zakat (Hanbali: the Zakat debt reduces the wealth by its amount).* |
| `debt_due_now` | Debts due now (credit cards, other liabilities by default, and overdrawn cash accounts) are subtracted, when the debt setting is "deduct". A liability with a zero or negative balance (an overpaid card) has nothing to deduct. | IslamQA and al-Mawsu'a al-Fiqhiyya: debt reduces zakatable wealth by its amount. The preferred view first sets debt against possessions the person does not need; see [Simplifications](#simplifications). |

### Payments

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `payments_credited` | Payments recorded in the lunar year before the Zakat date are taken off what is due. | Ibn Qudama, al-Mughni, Kitab al-Zakat (early payment counts for that year). |
| `past_years_owed` | Zakat owed from past years is listed and can be paid late, credited to its year. | al-Mawsu'a al-Fiqhiyya; Ibn Baz, fatwa 6500; Dar al-Ifta (Egypt). |
| `early_payment_allowed` | Early payment is offered once the nisab is reached and before the year completes. | Sunan Abi Dawud 1624 and al-Tirmidhi 678 (al-Abbas, from Ali); al-Mughni: permitted once the full nisab is owned. More than one year ahead has two narrations in al-Mughni; Sure credits only the current year. |

### Not counted (exclusions)

| Rule id | What Sure does | Source |
| --- | --- | --- |
| `personal_use_exempt` | Home, car, furniture and other things for personal use are left out. | Sahih al-Bukhari 1464 and Sahih Muslim 982 (Abu Hurayra: no Sadaqa on a Muslim's slave or horse); Ibn Qudama, al-Mughni: consensus that things kept for personal use carry no Zakat. |
| `jewelry_exempt` | Gold and silver jewelry worn for personal use is left out. | Team notes on gold: no Zakat on gold for adornment, only on stored gold. Sheikh Hasan al-Yaddak: same for silver. |
| `rented_property_exempt` | A rented-out property is not counted; the rent counts as cash. | Team notes: no Zakat on land or buildings that are rented out. |
| `receivable_doubtful_exempt` | Money owed to the user that is unlikely to be repaid is left out. | IslamQA: no Zakat on a doubtful debt; when it is received, the precaution is to pay for one year. |
| `deferred_debt_not_deducted` | Debts not due yet (loans by default) are not subtracted. | Follows from `debt_due_now`: only what is due now is deducted. |
| `unsupported_asset_type` | The account is set to "not counted", or its type is not supported (for example retirement accounts). | Outside what this feature covers. |
| `missing_exchange_rate` | The account could not be converted, so it is left out and a warning is shown. | Technical, not a ruling. |

## Settings

Each user has their own settings (`ZakatSetting.for(user)`).

| Setting | Choices | Default |
| --- | --- | --- |
| Zakat date | Hijri day and month | not set |
| Reminder email | none / 1 / 7 / 30 days before | none |
| Nisab based on | today's gold price / announced by a fatwa body / a fixed amount | gold price |
| Metal | gold (85 g) / silver (595 g) | gold |
| Gold purity | 24 / 22 / 21 / 18 karat | 24 |
| Debts | deduct debts due now / don't deduct | deduct |
| Long-term stocks | dividends only / full market value | dividends only |
| Currency (on the page) | any ISO 4217 currency | family currency |
| Language (on the page) | English / Arabic | the app language |

## Default categories

Without a choice on the Zakat accounts page, `ZakatAccountRule.default_category_for`
decides:

| Account type | Default category |
| --- | --- |
| Depository | Cash |
| Investment (gold subtype) | Gold, stored |
| Investment (retirement and pension subtypes) | Not counted |
| Investment (other) | Stocks held long term |
| Crypto | Crypto |
| Property, Vehicle, Other asset | Personal use |
| Credit card, Other liability | Debt due now |
| Loan | Debt due later |

Only users with full control of an account can change its category, because
the category applies to everyone in the family who can see that account.

## Assumptions

- **Hijri dates are approximate.** Sure uses the tabular (arithmetic) Islamic
  calendar, 30-year cycle, astronomical epoch. It can differ from moon sighting
  or Umm al-Qura by a day or two, and the page says "approx.".
- **Metal prices** come from Frankfurter (XAU and XAG per troy ounce, converted
  to grams in the Zakat currency), looking back up to five days for a quote.
  They are stored in Sure's `exchange_rates` table (XAU and XAG are ISO 4217
  codes), so each day is fetched once; a missing day fetches the whole
  lookback window in one request, and the monthly table fetches only the month
  ends it lacks. With no price, the nisab is unknown and the page asks for
  input.
- **Balances** are the latest balance on or before the date. For investment
  accounts, the account's cash is counted as cash and its holdings by the
  long-term stocks setting.
- **One Zakat date for everything.** Following the team notes, all money is
  zakated together on one yearly date, and money received during the year is
  counted with it. In the Hanbali school this is paying early (ta'jil) for
  money whose own year has not passed, which is permitted.

## Simplifications

- **Hawl** is checked at two points: the Zakat date and 354 days earlier. A dip
  below the nisab in between is not detected.
- **Debts** are subtracted directly. The preferred view in the notes first sets
  a debt against possessions the person does not need; Sure does not know which
  possessions are surplus.
- **Long-term shares** whose company assets are mostly trade goods should be
  zakated on capital and profit. Sure cannot tell, so the user picks "full
  market value" in settings for those.
- **The monthly table** is an estimate: it treats each month end as the Zakat
  date and skips the hawl check.

## Tests

- `test/models/zakat/calculator_test.rb`: one test per rule and setting, the
  hawl, currencies, missing rates and per-user access.
- `test/models/zakat/walkthrough_test.rb`: the explanation steps and the rules
  each one cites.
- `test/integration/zakat_recalculation_test.rb`: adding, editing and deleting
  a past balance through Sure's normal valuation form, with its sync jobs,
  changes the result; no Zakat-specific hook is involved. Imports and provider
  syncs write entries and rebuild balances through the same sync.
- `test/controllers/zakat_access_test.rb`: another family sees none of this
  family's accounts; a family member sees only accounts shared with them;
  settings are per user; only full-control users change an account's category.
- `test/controllers/zakat_controller_test.rb`: the page states, that every
  rule, kind, reason and category has English and Arabic text and evidence,
  and that every English Zakat string has an Arabic translation.
- `test/controllers/zakat_statements_controller_test.rb`: the printable
  statement holds the answer, every step and the evidence, in the chosen
  language.
- `test/controllers/zakat_preferences_controller_test.rb`: switching the
  currency and the language, refusing unknown ones, right-to-left Arabic
  pages, and the rest of Sure keeping its own language.
- `test/models/zakat/history_test.rb`: every unpaid year oldest first, unpaid
  Zakat carried forward as a debt, and late payments credited to their year.
- `test/models/zakat/inputs_test.rb`: the latest balance for each date, the
  same number of queries however many years are worked out, and a new balance
  or payment changing the result straight away (nothing is cached).
- `test/models/zakat/metal_price_test.rb`: price per gram, one request per
  lookback window, the pause after a failed request, and the last known price
  used (marked stale) when no fresh one can be had.
- `test/models/zakat/result_test.rb`, `hijri_date_test.rb`,
  `nisab_announcements_test.rb`, `fitr_test.rb`: the result's totals, the
  Hijri calendar, announced nisab amounts, and Zakat al-Fitr.
- `test/models/zakat_setting_test.rb`, `zakat_account_rule_test.rb`,
  `zakat_payment_test.rb`: validations, defaults, gold by weight, and payments
  with their account transaction.
- `test/controllers/zakat_payments_controller_test.rb`: paying (in the page
  currency, the oldest unpaid year first), refusing other users' accounts and
  future dates, and keeping the payment when its transaction can't be added.
- `test/controllers/zakat_settings_controller_test.rb`,
  `zakat_account_rules_controller_test.rb`, `zakat_fitr_controller_test.rb`:
  the settings dialog, per-account categories and weights, and Zakat al-Fitr.
- The failure states (no price, an old price, a missing exchange rate, an
  unexpected error, a failed lazy section) are covered in
  `zakat_controller_test.rb`.
- `test/helpers/zakat_helper_test.rb`, `test/jobs/zakat_reminder_job_test.rb`,
  `test/lib/tasks/zakat_demo_test.rb`: formatting (Latin currency codes on
  English pages), reminder emails in the chosen language, and the demo data.

## Not supported

- Moving money. Sure records payments; it does not transfer funds or charge
  cards.
- Checking that an early payment still counts if wealth later drops below the
  nisab by more than the amount paid early.
- Crops and fruit, and livestock (zakatable, but not represented in Sure).
- Retirement and pension accounts (excluded by default).
- Zakat on a doubtful debt for the year it is received.
- Changing an asset from personal use to trade during the year (a new hawl
  would start from that point).
- Company Zakat (AAOIFI 35 covers it; Sure handles households).
- An Arabic interface for the rest of Sure. The Zakat pages switch to Arabic
  and read right to left, but Sure's own menus stay in the app language.

## Decisions and open questions

1. **Gold purity for the nisab.** The gold notes say 85 g at 21 karat; the
   currency notes say 85 g of pure gold. **Decision:** default to pure gold
   (24 karat), as the currency notes state and as Dar al-Ifta in Jerusalem
   prices it; users can pick 21 karat in settings.
2. **Gold or silver nisab.** The trade goods notes say the silver nisab is
   usually better for the poor. **Decision:** default to gold, matching the
   currency notes and the local fatwa councils, who announce gold-based
   amounts; users can pick silver in settings.
3. **Crypto** has no source in the notes. It is counted at market value, like
   cash or trade goods; this needs a source.
