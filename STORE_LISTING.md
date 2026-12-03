# Klaro — Google Play Store listing

Reference copy for the Play Console listing + review forms. App id: `com.premm.klaro`.

---

## App name
**Klaro — Expense Tracker**

## Short description (≤ 80 chars)
Auto-logs your spending from bank SMS. No manual entry. Budgets, trends, privacy.

## Full description (≤ 4000 chars)

Klaro turns the transaction SMS your bank already sends into an effortless expense
tracker. No receipts, no spreadsheets, no typing in every coffee — the moment a
debit or credit alert arrives, it's parsed and logged automatically.

**Automatic, accurate logging**
Klaro reads bank and UPI transaction alerts and pulls out the amount, merchant,
date and direction (money in or out). It recognises the major Indian banks and
payment apps, dedupes repeat alerts so nothing is double-counted, and learns the
categories and names you prefer.

**See where your money goes**
• A clean monthly summary with a spending-by-category donut
• A daily spending chart for the current month
• A 6-month trends view so you can see if you're spending more or less over time
• Income vs spending net-flow, broken down by source

**Stay on budget**
Set an overall monthly limit or per-category budgets and get a heads-up
notification as you approach or cross them.

**Never miss a subscription**
Klaro detects recurring payments — subscriptions, EMIs and regular bills — and
predicts when each is next due. Cancelled something? Swipe to dismiss it.

**Built for privacy**
Your financial data stays on your device (and, if you choose, on a backend you
control). Klaro has no ads, no third-party trackers, and never sells your data.
Read the full policy: https://klaro-dashboard.vercel.app/privacy.html

**Optional companion dashboard**
Connect Klaro to your own sync server to view, search, edit and export your
transactions from a web dashboard.

Klaro was built to be the simplest possible way to actually know what you spend —
because the best expense tracker is the one you never have to think about.

---

## Category & rating
- **Category:** Finance
- **Content rating:** Everyone
- **Ads:** No
- **In-app purchases:** No

## Required URLs (hosted on the dashboard, static, no scripts)
- **Privacy policy:** https://klaro-dashboard.vercel.app/privacy.html
- **Data deletion** (Play data-safety requires this): https://klaro-dashboard.vercel.app/data-deletion.html
- **Terms of Service:** https://klaro-dashboard.vercel.app/terms.html
- **Security overview:** https://klaro-dashboard.vercel.app/security.html
- **Help / FAQ:** https://klaro-dashboard.vercel.app/help.html

## Contact
- **Email / support:** premmaradiya333@gmail.com

---

## Which build to submit

Klaro's main feature is SMS auto-capture, which only the **`full`** flavor has.
Google Play's SMS policy lists **"SMS-based money management (apps that track
and manage budget)"** as a permitted exception, reviewed case by case through
the Permissions Declaration Form. Plan:

1. Submit the **`full`** AAB with the declaration below.
2. If the SMS declaration is rejected, ship the **`play`** AAB (no SMS
   permissions; manual entry + paste-to-import) and update the listing copy,
   which currently promises automatic capture.

```
flutter build appbundle --release --flavor full --dart-define=KLARO_SMS=true
```

Before submitting, record the screen video the form asks for: fresh install →
the "Before Klaro starts" disclosure → Continue → Android SMS prompt → a bank
SMS arriving and being logged.

---

## Permissions — declarations for review (`full` build)

| Permission | Why Klaro needs it |
|---|---|
| `READ_SMS`, `RECEIVE_SMS` | **Core feature.** Detect and parse the user's own bank/UPI transaction alerts as they arrive, and in a catch-up scan of the inbox. This is the only way the app records spending automatically — its primary advertised purpose. |
| `READ_CONTACTS` | Optional. When a payment goes to a saved contact, show their saved name and file it as Personal. The contact list is read on the phone and never uploaded; only the matched payee name is stored with that one transaction. |
| `POST_NOTIFICATIONS` | Alert on a newly captured transaction or a budget threshold. |
| `RECEIVE_BOOT_COMPLETED` | Re-arm the SMS listener after a reboot so transactions aren't missed. |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keep SMS capture alive on phones that kill background apps. ⚠️ Also a Play-restricted permission — if review questions it, drop it and open `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` instead (needs no permission). |
| `INTERNET` | Sync the parsed transactions to the user's Klaro account (HTTPS only; release builds refuse plain HTTP). |

Both SMS and contacts are requested only after an in-app prominent disclosure
(`lib/screens/data_disclosure_screen.dart`) and an explicit **Continue**; back
or "Not now" means no prompt is shown.

**SMS justification statement (for the form):**
> Klaro is a personal budgeting app whose core feature is automatically
> recording the user's own bank and UPI transactions from the alerts their bank
> sends by SMS. It reads incoming SMS to recognise these transaction alerts and
> extract the amount, payee, date and direction (money in or out); all other
> messages, including personal messages and OTPs, are ignored. Parsing happens
> entirely on the device — message text is never uploaded or shared. Only the
> extracted transaction details are synced to the user's own Klaro account so
> they can view them on the web and restore them on a new phone. There is no
> alternative on-device API for bank transaction data, and without SMS access
> the app's core feature — budgeting without manual entry — does not work.
> Users see an in-app disclosure explaining this before the permission request,
> and can decline and add transactions manually instead.

---

## Data safety form answers

Verify each answer in Play Console against the current build before submitting.

**Data collected** (sent off the device to Klaro's servers — Vercel API +
Supabase Postgres/Auth, acting as service providers):

| Data type (Play category) | Collected | Why | Optional? |
|---|---|---|---|
| Financial info → *Purchase history / Other financial info*: amount, payee name, date, category, card/UPI, money in/out | Yes | App functionality (sync, web dashboard, restore) | Required for sync |
| Personal info → *Email address* | Yes | Account management (sign-in) | Required |
| Personal info → *Name* (from Google sign-in profile) | Yes | Account management; recognising transfers to the user's own accounts | Only with Google sign-in |
| App info and performance → *Crash logs / Diagnostics* | Only if built with `SENTRY_DSN` | Analytics of app stability; no PII (`sendDefaultPii = false`, request paths scrubbed) | — |

**Not collected:** SMS message text (processed on the device only — Play does
not count on-device processing as collection), the contact list, location,
device identifiers, advertising ID.

- **Shared with third parties?** No (Vercel/Supabase/Sentry are service providers processing on Klaro's behalf, which Play does not count as sharing).
- **Sold?** No. **Used for ads?** No.
- **Encrypted in transit?** Yes — HTTPS only.
- **Can users request deletion?** Yes — in-app (Settings → Danger zone → Delete account) and on the web at the data-deletion URL above.

---

## Assets still needed before publishing (portfolio-polish step)
- App icon 512×512 (export from the existing adaptive icon source).
- Feature graphic 1024×500.
- Phone screenshots (≥ 2): home summary + donut, spending trends, upcoming payments.
