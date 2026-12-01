# Financial business rules

This is the authoritative accounting contract. All examples are IDR. Product UI is Indonesian. Prototype samples are illustrative state transitions, not a complete recalculating ledger.

## Money and dates

- Persist amounts as integers: Dart `int`, SQLite INTEGER, PostgreSQL bigint. Never use binary floating point for money, parsing or rounding.
- Individual amount, fee, opening balance, obligation, reserve and budget limit: maximum `1,000,000,000,000` rupiah. Transactions/transfers/budget limits must be strictly positive. Fees, opening balances, obligations and reserve may be zero; negative input is invalid.
- Bound each computed balance and monetary aggregate to absolute `1,000,000,000,000,000` rupiah. Detect overflow before commit with checked arithmetic. Use a wider intermediate or explicit prechecks before multiplication; do not let SQL SUM or client arithmetic wrap. These limits are below signed int64 and exact JSON integer limits, but adapters must still preserve integer types.
- Accept unambiguous Indonesian integer input with optional `Rp` prefix and valid dot thousands grouping. Reject decimal fractions, malformed separators, exponents, signs on positive fields and out-of-range values. Empty input is not zero, except an explicitly optional opening balance/fee default displayed as 0. Format `Rp5.245.000`; negative balances `−Rp552.500`; expenses `−Rp35.000`; income `+Rp6.500.000`. Transfer principal is neutral, with source/destination labels.
- Accounting zone is `Asia/Jakarta` for this MVP, independent of device travel. Store `occurred_at` in UTC and its validated Jakarta `occurred_on` date. Monthly periods are date intervals `[first of month, first of next month)`. Timezone changes and multi-currency are out of scope.
- Opening balance has an `opened_on` date; movements cannot predate it. Future-dated financial movements are rejected in MVP. Safe-to-Spend's next income date is a planning input and may be future. Record edits preserve `created_at`; audit metadata is not the transaction's effective date.

## Posting

| Record | Wallet effect | Monthly income | Monthly expenses |
|---|---|---:|---:|
| Income amount A | +A to wallet | A | 0 |
| Expense amount A | −A from wallet | 0 | A |
| Transfer principal A, fee F | Source −(A+F), destination +A | 0 | F |
| Opening balance O | +O at opened_on | 0 | 0 |

`transactions` contains income or expense only. `transfers` is the sole canonical record of an internal movement, including `fee_amount`. Do not insert a separate fee transaction or debit/credit transaction rows. Database views derive the two wallet legs and optional fee reporting leg. Fee expense uses the system expense category `Biaya transfer`; it is included once in expense totals and in a budget only if that category has a budget. The transfer form need not add a fee-category picker.

Wallet balance at date D = opening balance, if opened_on <= D, + non-deleted income − non-deleted expense + non-deleted incoming transfer principal − outgoing principal − outgoing fees through D. The total includes every non-deleted wallet, including archived wallets, because archive does not remove money. Active-wallet previews and choices may hide archived wallets; label filtered subtotals clearly.

Source and destination must differ and belong to the same user. Save the whole transfer and outbox atomically. A negative projected balance is permitted only after explicit confirmation for the exact draft and current local revision; a changed amount, wallet or stale balance invalidates consent. Reuse the negative-balance confirmation pattern for other financial corrections that create a negative balance. Server replication of independently consented offline records may reveal a negative merged balance: retain records, show the deficit, and never silently drop one payment or claim bank authorization.

## Editing, deletion and archive

Edit a record by UUID using its expected local revision; revalidate amount, owner, category type, date, references and projected balance. Derived views naturally reverse the old effect and apply the new one within the same commit. Moving a date between months updates both month totals. Save twice with the same command/operation ID cannot create another record.

Delete a transaction only after confirmation. Set a versioned tombstone; exclude it from financial views and retain its references for sync. Cancel changes nothing. Deleting a budget removes only the limit, never its transactions. Transfer edit/delete is not exposed in the frozen MVP navigation; repository/schema tombstone rules still define an atomic full-record reversal, with principal and fee handled together if later exposed through an approved change.

Archive wallets/categories with `archived_at`, never by deleting dependent records. They disappear from new selectors; historical rows retain IDs and display names. Existing records may retain an archived reference when editing a note/date, but cannot newly select an archived item. Transaction kind must match category kind. Category kind becomes immutable once referenced; name/icon/color can change. The system fee category cannot be archived or change kind.

Opening-balance edits change the wallet's historical starting basis and current balance. Require an explicit summary/confirmation through the existing confirmation pattern, then version and sync the wallet mutation. Opening balance is never disguised as income. Wallet type/name changes do not move money. No hard-delete cascade is allowed through financial records.

## Budgets

One live budget per owner + expense category + month. A deleted limit may be recreated with a new UUID. Spending is the sum of non-deleted expense transactions and canonical transfer fees in that category/period, even if its category or wallet is archived. Unbudgeted expenses count in dashboard expense totals but not in the sum of assigned budget spending; label that distinction when they differ.

`remaining = limit − spent` may be negative. Progress bar width clamps to 0–100%, while displayed percentage can exceed 100%. Use rational integer comparisons: normal below 80%, warning at >=80% and <100%, limit reached at >=100%. Round category display to nearest whole percent, half up: `(spent*100 + limit~/2) ~/ limit`; overview to one decimal similarly using a factor of 1000, rendered with Indonesian decimal comma. Do not derive thresholds from rounded display values.

## Safe-to-Spend

Select active wallets explicitly or select all active wallets. Store selection mode and IDs, obligations, reserve and next income date. An archived selected wallet is excluded and the configuration shows a warning; if none remain, show the unconfigured state. Obligations/reserve reserve cash for planning only: saving them creates no ledger expense.

`available = selected balances − planned obligations − emergency reserve`.

`remaining_days = next_income_local_date − today_in_Jakarta` in calendar dates. Today is included, income date is excluded. For 24 November to 4 December 2026, this is 10 days. Do not divide milliseconds by 24 hours.

If unconfigured: show the configuration prompt, not a promised allowance. If days <=0: allowance = 0 with expired-date guidance; never divide by zero. Otherwise `allowance = max(0, available) ~/ remaining_days`, integer floor. Keep any negative available amount visible as a deficit. Remainder stays reserved; no rounding up. Recompute on financial changes and local midnight; the displayed allowance does not itself post spending.

## Frozen reference and future test vectors

Design reference time: **24 November 2026, Asia/Jakarta**, separate from review date 26 November. Next income: 4 December 2026.

| Check | Expected |
|---|---|
| Wallets 2,450,000 + 1,295,000 + 1,500,000 | 5,245,000 |
| November income 6,500,000 − expense 1,255,000, with zero November opening carry | 5,245,000 |
| Budget 2,150,000 − 1,255,000 | 895,000; overall 58.4% used |
| Food 520,000 / 600,000 | 87%; 80,000 left; warning |
| Shopping 385,000 / 700,000 | 55%; 315,000 left |
| Transport 350,000 / 850,000 | 41%; 500,000 left |
| Limits 600,000 + 700,000 + 850,000; spent 520,000 + 385,000 + 350,000 | 2,150,000; 1,255,000 |
| Transfer 200,000 + fee 2,500 from baseline BCA to DANA | BCA 2,247,500; DANA 1,495,000; all-wallet total 5,242,500; extra expense 2,500 |
| Same transfer with zero fee | BCA 2,250,000; DANA 1,495,000; total unchanged |
| Transfer 3,000,000 + fee 2,500 | Projected BCA −552,500; require confirmation |
| Expense edit 35,000 -> 40,000 | Wallet and remaining budget decrease by 5,000 |
| Delete expense 35,000 | Wallet and remaining category budget increase by 35,000 |
| 520,000 / limits 650,000; 520,000; 400,000 | 80%; 100%; 130% respectively |
| 5,245,000 − 3,405,000 − 1,000,000 | Available 840,000; 10 days => 84,000/day |
| Same reserves using BCA only | Available −1,955,000; allowance 0 |
| Available 10, days 3 | Allowance 3; residual 1 |
| Available 840,000, next date today or yesterday | Allowance 0; expired-date state |
| Empty wallet selection or missing next date | Unconfigured, no division |
| Max individual amount + 1, negative fee, fractional input | Validation error; no row/outbox |

### Reconciled seed guidance

The visible recent list is a subset, and the opening balances on wallet detail are lifetime starting balances, not November's carry. For a future deterministic fixture: use BCA opening 1,200,000, DANA 850,000 and cash 1,500,000 on 1 October; offset each with October expenses so all have zero carry on 1 November. In November post 6,500,000 income to BCA, expenses 385,000 from BCA, 350,000 from DANA, 520,000 from cash; zero-fee transfers BCA->DANA totaling 1,645,000 and BCA->cash totaling 2,020,000. This produces the frozen balances exactly. Split those totals to include the visible 200,000 transfer, 35,000 lunch, 185,000 shopping and 24,000 transport rows; do not add them a second time. The 2,500-fee transfer is an independent post-baseline test scenario. No such seed database has been executed yet.
