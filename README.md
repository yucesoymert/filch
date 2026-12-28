<p align="center"><img src="design/icons/receipt-mask-icon-square.png" width="96" alt="Filch icon"></p>

<h1 align="center">Filch</h1>

<p align="center"><b>Your month, on one receipt.</b><br>
Filch reads the receipts already in your Gmail and the card statement your bank hands you,<br>
and keeps one honest total in your Mac's menu bar. You don't type anything in. Free and open source.</p>

<p align="center">
<b>No typing</b> · <b>Every card, in-store too</b> · <b>Nothing counted twice</b> · <b>Nothing leaves your Mac</b>
</p>

> **Heads up: early days.** It works on my Mac and reads real receipts and statements, but there's nothing to download
> yet. If you're comfortable building from source, come along. The [plan](docs/plan.md) shows where it's headed.

![The Filch panel in its light, Dark and Midnight looks: the month's total, every payment or one line per store, and the last Gmail scan](docs/screenshots/panel.webp)
<sub>The menu bar panel: light, Dark (added up per store) and Midnight. Every payment in these screenshots is made up.</sub>

## Why you'll like it

Budget apps want you to log every coffee, or they want your bank password. Most people give up on both by the second
week. Filch takes a lazier route: the money trail already exists.

- **Your inbox already has the receipts.** App Store, food delivery, online shops, subscriptions. Filch finds them
  and reads them for you.
- **Your bank already has the rest.** The bakery, the taxi, the grocery run never send an email, but they are on your
  card statement. Drop the PDF on Filch and every line lands in the right month.
- **It never counts a payment twice.** A purchase that is both in Gmail and on the statement shows up once, under
  the receipt's name and the amount your card was actually charged.
- **It stays yours.** No account, no server, no bank login. Receipts and statements are read on your Mac.

The result is a calm, honest answer to "how much did I spend this month, and on what?", one click from your clock.

## What it does

**Collects your spending**
- **Reads your Gmail receipts.** Apple's on-device model reads each receipt mail and pulls out who got paid and how
  much. Filch only trusts a total that appears in the mail exactly as read, so it won't make numbers up. App Store
  receipts show the app you paid for, not just "Apple".
- **Reads card statements.** Add your bank's statement PDF (⌘O, or drop it on the window) and every purchase becomes
  a payment: installments go to their own month, payments to the card are skipped, refunds count as refunds, and
  dollar lines keep their dollar amount. Some banks' PDFs lose Turkish letters ("POD UM PARK"); Filch reads them back
  from the page itself ("Podium Park"). Tested with QNB statements so far.
- **Reads single receipts.** A bank's dekont or any PDF receipt works too.
- **Never counts twice.** A statement line that matches a Gmail receipt (same amount, within five days) is left
  out, one receipt per line. App Store charges reach your card a few percent above the receipt; Filch still matches
  them and counts what you actually paid. If you paid in installments, the installments count and the shop's mail doesn't.

**Shows where it went**
- **Lives in the menu bar.** Click the icon to see this month's total, every payment and when Gmail was last
  checked. One click adds them up per store. Flip back through earlier months, and watch the total count its way there.
- **Opens the whole month.** Details (⇧⌘D) shows a chart by category, every payment on one long receipt, and a filter
  for a single store. The title says where the month came from ("Gmail + Statement"), and payments from a PDF carry a
  small tag. All your months wait in the sidebar; fold it away with ⌃⌘S.
- **Follows your card.** Pick the day your statement closes in Settings, and every total, month and export runs from
  statement to statement (14 Nov – 13 Dec) instead of by calendar month.
- **Learns your categories.** A game filed under subscriptions? Click the category and pick another, or make your own.
  Filch moves every payment to that store, and remembers it for the next one.

**Gets the numbers right**
- **Speaks your currency.** Paid in dollars? Each payment is converted at the official TCMB rate of the day you paid,
  and that rate is saved, so last month's total never shifts. Pick a main and a second currency (TRY, USD, EUR, GBP
  and more); both the panel and the details window show your total in each.
- **Asks about strangers.** Anyone can write a mail that looks like a receipt. If Gmail can't confirm who sent it, Filch
  keeps it out of your total and asks you first.
- **Works in the background.** Opening a month you've never looked at starts one quiet scan. Close the panel and it
  keeps going, and the totals count up as receipts land.
- **Dresses for the dark.** Light mode is warm receipt paper. Dark mode comes in two themes: Dark, macOS's own gray,
  and Midnight, a violet navy. The chart has five palettes of its own.
- **Shares nicely.** Export a month as a PNG or PDF. Email addresses, card digits and invoice numbers stay out.

**Coming next:** adding a payment by hand, automatic background sync, statements from more banks, linking refunds to
their purchases, and asking about receipts Filch couldn't read too.

## A closer look

<img src="docs/screenshots/details-midnight.webp" alt="The details window in Midnight: months in the sidebar, the month's sources, a category chart with the total in lira and dollars, and the payments with Statement and Receipt tags">
<sub>Details: where the month came from, the month by category, then payment by payment. Shop payments come from the
card statement, the book from a PDF receipt, the rest from Gmail. The total is in lira and dollars.</sub>

<table>
<tr>
<td width="50%"><img src="docs/screenshots/details-light.webp" alt="The details window in light mode, on warm receipt paper"></td>
<td width="50%"><img src="docs/screenshots/details-light-rail.webp" alt="The details window in light mode with the sidebar folded into a rail of month tiles"></td>
</tr>
<tr>
<td><sub>Light mode: warm receipt paper.</sub></td>
<td><sub>The sidebar folded into month tiles (⌃⌘S).</sub></td>
</tr>
</table>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.webp">
  <img src="docs/screenshots/settings-light.webp" width="480" alt="Settings: dark mode theme, main and second currency, and the Gmail connection">
</picture><br>
<sub>Settings (⌘,): theme, currencies and your Gmail connection.</sub>
</p>

## How it works

1. **Connect Gmail once** with your own Google client ([5-minute setup](docs/gmail-setup.md)). Filch scans the month
   you open and catches receipts that arrive later.
2. **Add your card statement** at the end of the month (optional). Filch reads it line by line and leaves out what
   Gmail already had.
3. **Look.** The panel holds this month's total; Details shows where it went.

## Your data stays yours

- **No server, no account.** Filch talks to Google and to the TCMB rate page, and that's it.
- **You bring the key.** Gmail access uses your own Google OAuth client, with read-only access. Your mail goes from
  Google straight to your Mac.
- **Read on your Mac.** Receipts are read by Apple's on-device model (macOS 26+ with Apple Intelligence). Statements
  are read by plain rules, with Apple's on-device text recognition for missing letters. Nothing is sent to an AI
  service. Without the model, Filch falls back to built-in rules for Apple receipts.
- **Only what it needs.** Filch keeps the payment (date, merchant, amount, currency, category, order number, the rate
  it used) and enough to recognise a mail or PDF it has seen. Mail text is dropped right after reading, and PDFs aren't
  copied. The whole ledger is a small file in `~/Library/Containers/com.yucesoymert.filch`.
- **Fenced in by macOS.** Filch runs in Apple's App Sandbox: it can't open any of your files except the ones you choose
  or drop on it. [Filch.entitlements](Filch.entitlements) is the full list of what it may do.

The [privacy policy](docs/privacy.md) has the full list.

## Build it yourself

You'll need macOS 14+ and Xcode 16+ (Swift 6 toolchain). There's no Xcode project, just SwiftPM.

```sh
swift test                              # receipt checks, statements, dedup, TCMB rates, rounding, export
./build-app.sh && open build/Filch.app  # signed with your Apple Development cert if you have one
```

Just looking? Click **Try Sample Data** in the panel: half a year of made-up payments, no Gmail needed. When you're ready,
open Settings from the gear, connect Gmail with your own client, and watch this month fill in.

| Folder | What's inside |
|---|---|
| `Sources/FilchCore` | The brains, no UI: receipt checks, statement lines, the SwiftData ledger, dedup, TCMB rates |
| `Sources/Filch` | The app: menu bar panel, details window, settings, Gmail sign-in, on-device reading, PDFs, export |
| [docs/](docs) | [Gmail setup](docs/gmail-setup.md), [privacy policy](docs/privacy.md), and the [plan](docs/plan.md) ([Türkçe](docs/plan.tr.md)) |
| [design/](design) | UI mocks and the app icon (SVG master) |

Your bank's statement doesn't read right? Open an [issue](https://github.com/yucesoymert/filch/issues) with the line
layout (made-up numbers, please), and it can learn a new bank.

## License

[MIT](LICENSE). Take it, tweak it, make it yours.
