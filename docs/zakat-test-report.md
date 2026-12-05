# Zakat feature: test report

- **Tested:** `zakat-yaman` at 5a8667f60, on the live Codespace, 5 December 2026 (≈ 25 Jumada al-Akhirah 1448 AH).
- **Account:** a new family, "Zakat QA". It is not the demo family and not `user@example.com`.
- **Family settings:** currency ILS, country Palestine.
- **Locally:** `zakat-yaman` passes all 148 Zakat tests (models, controllers, integration, mailer, job). With the fixes below, `zakat-malek` passes 153.
- **Live site:** still runs `zakat-yaman`, so these fixes are not live yet.

**Gold price on the day:** the nisab was ₪33,020.59, so gold was 33,020.59 / 85 = **₪388.4775 per gram**. The arithmetic below uses this price.

## Summary

| Area | Cases run | Passed | Failed | Not run |
| --- | --- | --- | --- | --- |
| A. Account types and categories | 10 | 7 | 3 (ZQ-04, ZQ-05, ZQ-06) | 1 (shared account) |
| B. Changing data | 5 | 5 | 0 (minor ZQ-08) | 1 (CSV import) |
| C. Settings | 5 | 5 | 0 | email delivery not checked |
| D. Payments | 7 | 5 | 2 (ZQ-01, ZQ-02), both fixed | family member deleting |
| E. Past years | 3 | 2 | 1 (ZQ-03), fixed | 0 |
| F. Currency and language | 3 | 3 | 0 (cosmetic ZQ-11, ZQ-12, ZQ-18) | 0 |
| G. Other pages | 4 | 4 | 0 (minor ZQ-13, ZQ-14) | 1 (AI chat) |
| H. Access and safety | 2 | 2 | 0 (minor ZQ-10) | 1 (second member, live) |
| I. Usability | 2 | 1 | 1 (ZQ-16) | 0 |
| J. Speed | 1 | 0 | 1 (ZQ-17) | 0 |

## Data used and expected results

All accounts are in ILS unless marked. Accounts opened "today" start on 5 Dec 2026. **QA Stocks** was opened without a date, so Sure backdated it about 2 years.

| Account | Type | Balance | Category tested |
| --- | --- | --- | --- |
| QA Savings ILS | Savings, opened 2022-06-01 | 100,000 | Cash |
| QA Stocks | Investment (brokerage) | 10,000 | long-term / trading |
| QA Crypto | Crypto | 5,000 | Crypto |
| QA Gold | Investment (gold) | 20,000 | by balance and by weight |
| QA Jewelry | Other asset | 30,000 | Gold jewelry |
| QA Receivable | Other asset | 8,000 | collectible / doubtful |
| QA Inventory | Other asset | 12,000 | Goods for sale |
| QA Card | Credit card | 3,000 | Debt due now |
| QA Loan | Loan | 50,000 | due later / due now |
| QA USD | Checking, **USD** | $1,000 | Cash |
| QA Flat | Property | 500,000 | Personal use |

### Checks that passed (expected = actual)

**Past years, savings only, no Zakat date set (E)**

| Zakat date | Expected | Actual |
| --- | --- | --- |
| 19 Jan 2023 | No Zakat: the hawl start is before the account opened ("Year not complete") | Matches |
| 8 Jan 2024 | 2.5% × 100,000 = 2,500 | Matches |
| 27 Dec 2024 | 2.5% × (100,000 − 2,500) = 2,437.50 | Matches |
| 16 Dec 2025 | 2.5% × (100,000 − 4,937.50) = 2,376.5625 | ₪2,376.56 |
| Today | 2.5% × (100,000 − 7,314.0625) = 2,317.15 | ₪2,317.15 |

Still owed from past years: ₪7,314.06. Hijri date of 16 Dec 2025: "about 26 Jumada al-Akhirah 1447". Both match.

**All accounts at default categories (A)**
- Counted: 100,000 + 20,000 + 10,000 + 5,000 + 3,273.40 = **₪138,273.40**. The $1,000 converts at 1 USD = 3.2734 ILS.
- Debts: 3,000 (card) + 7,807.81 (past years) = **₪10,807.81**.
- Net: 127,465.59. Zakat: **₪3,186.64**. Matches.
- QA Stocks changed the past years because Sure backdated it: 2.5% × 10,000 + 2.5% × 9,750 = +493.75.

**Category changes, each relative to the previous state (A)**

| Change | Expected | Actual |
| --- | --- | --- |
| Receivable set to collectible | +8,000 counted, +200 Zakat (3,386.64) | Matches |
| Receivable set back to doubtful | Back to 3,186.64 | Matches |
| Inventory set to trade goods | +12,000 counted, +300 Zakat (3,486.64) | Matches |
| Jewelry set to gold jewelry | Exempt, no change | Matches |
| Loan set to due now | −50,000 net, Zakat 2,236.64 | Matches |
| Debt mode "none" | Net 150,273.40; neither the card nor past Zakat is deducted; Zakat 3,756.84 | Matches |
| QA Crypto disabled | −5,000 counted, −125 Zakat | Matches |

**Gold by weight, 10 g at ₪388.4775/g (A4)**

| Karat | Expected | Actual |
| --- | --- | --- |
| 24 | ₪3,884.78 | ₪3,884.78 |
| 22 | × 22/24 = ₪3,561.04 | ₪3,561.04 |
| 21 | × 21/24 = ₪3,399.18 | ₪3,399.18 |
| 18 | × 18/24 = ₪2,913.58 | ₪2,913.58 |

**Nisab settings (C)**

| Setting | Expected | Actual |
| --- | --- | --- |
| Silver | 595 g × price | ₪2,821.07 (₪4.7413/g) |
| 21-karat gold | 33,020.59 × 21/24 = 28,893.02 | ₪28,893.01 (computed from the exact price per gram) |
| Islamic Council for Fatwa (48) | ₪32,000 | ₪32,000 |
| Dar al-Ifta, Jerusalem | JOD 7,000 converted | ₪32,315.50 |
| Manual nisab equal to net wealth (162,273.40) | "Zakat due" | "Zakat due" |
| Manual nisab +0.01 (162,273.41) | "Below nisab" | "Below nisab" |
| Manual nisab −5, or day 31 | Rejected | 422: "Manual nisab amount must be greater than 0"; nothing saved |
| Month 13, karat 25, reminder 3 | Rejected | 422 |

**Zakat date 1 Ramadan, reminder 7 days before (C3, C4)**
- Next date: "around February 07, 2027, in 64 days". Correct: 26 + 31 + 7 = 64 days.
- Past years moved to their Ramadan dates: 10 Mar 2024, 28 Feb 2025, 17 Feb 2026.

**Payments (D)**
- **Default amount:** the form opens on the oldest unpaid year (1445), with 2,500.
- **Partial payment:** 1,000 from QA Savings, with a transaction.
  - 1445 still owed: 1,500.
  - Savings balance dropped by 1,000.
  - Later years: 1446 = 2.5% × (110,000 − 1,500) = 2,712.50; 1447 = 2,644.69.
  - Today: 3,485.41.
  - All match.
- **Rest of 1445 (1,500):** 1445 shows "Paid". The default moves to 1446.
- **Invalid payments rejected:** a future date, 0, and −10 all return 422.
- **Early payment during "Year not complete" (B6):**
  - Estimate shown: 2.5% × 164,523.40 = **₪4,113.09**. Matches.
  - After a 1,000 early payment, restoring the hawl gives due ₪3,983.55, already paid 1,000, left 2,983.55. Matches.
- **Delete a this-year payment:** the paid line disappears. The balance comes back after about 5 s (see ZQ-08).

**Past valuations (B1, B2)**
- **Today's balance changed to 120,000:** +21,000 counted, +525 Zakat. Shown at once.
- **Past valuation of 200,000 on 1 Jun 2025:**
  - 1447 = 2.5% × (210,000 − 2,750) = 5,181.25.
  - Total owed: 7,931.25. Today: ₪3,983.55.
  - The monthly table shows ₪210,000 for each month from December 2025 to November 2026.
  - All match.

**Currencies (F)**
- USD: $1,216.46 (1 ILS = 0.3055 USD).
- SAR: **SAR 4,561.72** in Latin letters on the English page.
- AED: AED 4,467.35, paid AED 1,121.90 (= 1,000 × 1.1219).
- JOD: 3 decimals, 1 USD = 0.709 JOD.
- Every currency shows its exchange-rate rows in step 1.

**Zakat al-Fitr (G2)**

| Input | Expected | Actual |
| --- | --- | --- |
| 4 people, 12.5 per person | 10 kg, ₪50 | Matches; `12,5` also accepted |
| 0, −3 or "abc" people | Counted as 1 person, 2.5 kg | Matches |

**Statement (G1)**
- Figures, steps, previous years and payments match the page.
- Arabic version is right to left (`dir="rtl"` on the container).

**Access and safety (H2, H3)**
- Deleting a made-up payment id returns 404.
- Changing a rule on a made-up account id returns 404.
- A forged `account_id` on a payment is ignored. The payment is saved without a transaction.
- A bad category, currency or locale is not saved.
- Signed out, every Zakat URL redirects to the sign-in page, `/zakat/fitr` included.

## Bugs

### ZQ-01: Payments for past years are never listed, so they cannot be deleted (major, fixed)
- **Page:** `/zakat`
- **Language / currency:** en / ILS
- **Steps:** Pay 1,000 for 1445 AH from "Previous years". Open the payments section on `/zakat`.
- **Expected:** the payment is listed with a delete button.
- **Actual:**
  - Only payments for this year are listed (`credited_on(Date.current)`). Payments for past years appear nowhere.
  - The only way to fix a wrong late payment is the database.
- **Fix:** commit `4c8f735ec`. The section now lists every payment as "Your Zakat payments (n)", each marked "For this year" or "For 1445 AH".
- **Test:** `zakat_controller_test.rb`, "lists payments for past years with their year, so they can be deleted".

### ZQ-02: "Left to pay: ₪0.00" when Zakat is not due yet (major, fixed)
- **Page:** `/zakat`
- **Language / currency:** en / ILS
- **Steps:** Drop below the nisab 354 days ago, so the year is not complete. Record an early payment of ₪1,000.
- **Expected:** "Already paid: ₪1,000.00", with no amount left. Nothing is due yet, and the estimate is ₪4,113.09.
- **Actual:** "Already paid: ₪1,000.00. Left to pay: ₪0.00.", which reads as fully paid. The same text appears when below the nisab.
- **Fix:** commit `4c8f735ec`. When Zakat is not due, the page shows only the amount paid, in en and ar.
- **Test:** `zakat_controller_test.rb`, "a payment before Zakat is due shows what was paid without an amount left".

### ZQ-03: Paying an old year late raises the Zakat of later years (major, fixed)
- **Page:** `/zakat`, Previous years
- **Language / currency:** en / ILS
- **Steps:** With 1445 owing ₪1,500, pay that 1,500 today.
- **Expected:**
  - On 28 Feb 2025, the 1446 Zakat date, the 1,500 was still owed, so 1446 still deducts it: 2.5% × (110,000 − 1,500) = **₪2,712.50**.
  - Total owed falls by exactly 1,500, from 6,857.19 to 5,357.19.
- **Actual:**
  - 1446 rose to **₪2,750.00** and 1447 to ₪2,681.25.
  - Total owed fell to ₪5,431.25, only 1,425.94 less.
- **Cause:** the year-to-year deduction used what is unpaid *today*. This was documented as a simplification, but it contradicts the al-Mughni rule the docs cite.
- **Fix:** commit `0a34591a7`. Each later year deducts what an earlier year still owed on the later year's own Zakat date. The paragraph in `docs/zakat.md` is updated.
- **Tests:** `history_test.rb`, "paying an old year late does not raise the years after it" and "a past year paid before the next Zakat date is not deducted from it".

### ZQ-04: Gold "owned since" under a lunar year ago still counts this year (major: spec conflict, needs a decision)
- **Page:** `/zakat/accounts`, then `/zakat`
- **Language / currency:** en / ILS
- **Steps:** Set QA Gold to 10 g, 24 karat, owned since 2026-06-01, which is 187 days ago.
- **Expected (test brief):** it does not count for this year.
- **Actual:**
  - Counted in full this year: ₪3,884.78.
  - It is left out of the hawl check and of past years only. Zakat rose from ₪3,080.97 to ₪3,083.76, because past years now owe less.
- **Conflict:** `docs/zakat.md` ("One Zakat date for everything") says money gained during the year is zakated with the rest (ta'jil). That is what the code does.
- **Decision needed:** pick one rule and update either the brief or the code. I did not change it.

### ZQ-05: A manual investment marked "Stocks held long term" counts in full as cash (major, not fixed)
- **Page:** `/zakat`
- **Language / currency:** en / ILS
- **Steps:** Create an investment account (brokerage) with balance ₪10,000 and leave the default "Stocks held long term (dividends only)".
- **Expected:** the shares are not counted, so +0 Zakat.
- **Actual:** "QA Stocks: Cash counts in full ₪10,000.00", which adds ₪250 Zakat. Switching to "Stocks held for trading" or to "full value" changes nothing.
- **Cause:** Sure stores a manual investment's balance as `cash_balance`, with no holdings. `add_long_term_investment_lines` counts cash in full and finds 0 in holdings.
- **Suggestion:** when an investment has no holdings, treat its balance as holdings for the stock categories. If not, say on the accounts page that a manual balance counts as cash.

### ZQ-06: No "Rented property" category (minor)
- **Page:** `/zakat/accounts`
- **Steps:** Open the category list for QA Flat (Property).
- **Expected:** a "Rented property" choice. Rule `rented_property_exempt` and reason `exempt_rented_property` both exist.
- **Actual:** the choice is missing from `ZakatAccountRule::ASSET_CATEGORIES`.
  - The amount is the same (personal use is also exempt).
  - The page cites the wrong rule and evidence.
- **Note:** a model change (Track A), so I did not touch it.

### ZQ-07: The monthly table ignores unpaid past-year Zakat (minor)
- **Page:** `/zakat`, Month by month
- **Language / currency:** en / ILS
- **Expected:** for the same wealth, roughly the page figure: ₪3,983.55 after deducting ₪7,931.25 owed.
- **Actual:** 30 Nov 2026 shows 2.5% × 210,000 = ₪5,250.
- **Suggestion:** deduct the past Zakat still owed, or say in the note that past years are not taken off.

### ZQ-08: After deleting a payment, the page shows the old figure for a few seconds (minor)
- **Steps:** Delete a payment recorded with a transaction.
- **Expected:** ₪3,521.05 at once.
- **Actual:** ₪3,508.55 straight after the redirect, then ₪3,521.05 about 5 s later.
- **Cause:** `destroy_with_entry!` syncs the account in a background job. Creating a payment updates at once.

### ZQ-09: "Pay early" opens a payment for the oldest unpaid past year (minor)
- **Steps:** Use the state of ZQ-02, with 1446 still owed. Click **Pay early**.
- **Expected:** a payment for this year, or the early-payment explanation.
- **Actual:** "Paying the Zakat owed for 1446 AH", ₪2,750.
- **Note:** paying the debt first is defensible, but the button label does not say so.

### ZQ-10: A forged `applies_on` far in the past is accepted (minor, now visible after the ZQ-01 fix)
- **Steps:** POST a payment with `applies_on=1990-01-01`.
- **Expected:** 422.
- **Actual:** 200. It counts for no year.
  - Before the ZQ-01 fix it was invisible.
  - Now it is listed as "For 1410 AH" and can be deleted.
- **Suggestion:** validate that `applies_on` is today or a past Zakat date in History.

### ZQ-11: English text on Arabic pages (cosmetic)
- **Language:** ar
- **Actual:** the alert reads "Warning: ما زال عليك …". "(opens in new tab)" is still in English on the Print link.
- **Cause:** both come from Sure's shared components, in the app language.

### ZQ-12: Disclosure arrows point the left-to-right way on Arabic pages (cosmetic)
- **Language:** ar, phone 375 px
- **Actual:** "كيف حسبناها", "السنوات السابقة" and the other sections show ">" on the left.
- **Expected:** in right-to-left, the arrow points left, or down when open.
- **Screenshot:** [ar-mobile-chevrons.jpg](zakat-test-report/ar-mobile-chevrons.jpg)

### ZQ-13: The Arabic statement has `<html lang="en">` (minor)
- **Page:** `/zakat/statement`, ar
- **Effect:** screen readers and the print engine treat the Arabic text as English. Only the inner container has `dir="rtl"`.

### ZQ-14: The statement header ends with a stray separator (cosmetic)
- **Actual:** "Prepared for QA Tester, Zakat QA ·".

### ZQ-15: "1 account with a zero balance is not listed" with no zero-balance account (cosmetic, unclear)
- **Steps:** Step 1 of "See how we worked it out", with only QA Savings and QA Stocks.
- **Likely cause:** the empty holdings line of the manual investment (see ZQ-05).

### ZQ-16: Small tap targets for elderly users (minor)
- **Size:** phone 375 px
- **Measured:**
  - The "change" link in the method line is 28 × 18 px.
  - The disclosure headers are 20 px tall.
  - Both are well under 44 px.
- **Fine:** every link, button and summary shows the hand cursor, and body text is large.

### ZQ-17: `/zakat` takes about 1.2 s in the browser (minor)
- **Data:** this family, 4 past years.
- **Timings, median of 5 warm loads:**

| Page | Browser | Server (`X-Runtime`) |
| --- | --- | --- |
| `/zakat` | 1,176 ms | ~0.55 s |
| Previous years frame | 339 ms | 0.22 s |
| Monthly | 313 ms | — |
| Statement | 332 ms | — |
| Sure's home page, for comparison | — | ~0.9 s |

- **Note:** most of the browser time is network and Sure's layout and sidebar.

### ZQ-18: In Arabic, money and punctuation run together (cosmetic)
- **Actual:** on a phone the paid line wraps as ".2,983.55₪", with the full stop at the start of the line.
- **Screenshot:** [ar-mobile-top.jpg](zakat-test-report/ar-mobile-top.jpg)
- **Suggestion:** wrap amounts in `<bdi>`.

### Observations (not bugs)
- An account marked "exclude from reports" still counts for Zakat. That seems right, since the money is still owned. Disabled accounts are left out.
- **Paid from** lists only cash accounts in the payment currency. Investment and crypto accounts are not offered, by design.
- The Read aloud button shows on English pages. It is hidden on desktop Arabic, where there is no Arabic voice, as specified.

## Could not test

- **H1, A11, D6 (second family member, shared accounts):** the invitation link is only sent by email, which I can't reach on the Codespace. The local `zakat_access_test.rb` covers these cases and passes.
- **G5 (AI chat):** AI chats are off for the new account. Turning them on means consenting to send data to the AI provider, so I left that to you.
- **G3 (read aloud):** I couldn't hear the audio. I checked only when the button shows or hides.
- **C4 (reminder email):** the setting saves; delivery was not checked.
- **B4 (CSV import):** skipped for time. Imports use the same balance sync as B1/B2, which passed.
- **Printing on paper:** only the statement's content was checked, not the printed pages.

## Commits on `zakat-malek`

| Commit | Fixes | Tests |
| --- | --- | --- |
| `4c8f735ec` List all Zakat payments and drop "left to pay" before Zakat is due | ZQ-01, ZQ-02 | 2 new controller tests |
| `0a34591a7` Deduct earlier years' Zakat as owed on each later Zakat date | ZQ-03 | 2 new History tests |

Checks: 153 Zakat tests pass (models, controllers, integration, AI functions), RuboCop and ERB lint are clean, and Brakeman reports no warnings.
