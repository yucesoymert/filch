<p align="center"><img src="design/icons/receipt-mask-icon-square.png" width="96" alt="Filch icon"></p>

<h1 align="center">Filch</h1>

<p align="center"><b>Where did all my money go this month?</b><br>
Filch knows. It quietly reads the receipts already sitting in your Gmail and keeps a running tally<br>
in your Mac's menu bar, one click away.</p>

> **Heads up: early days.** It works on my Mac and reads real receipts, but there's nothing to download yet.
> If you're comfortable building from source, come along. The [plan](docs/plan.md) shows where it's headed.

![The Filch panel in its light, Dark and Midnight looks: the month's total, every payment or one line per store, and the last Gmail scan](docs/screenshots/panel.png)
<sub>The menu bar panel: light, Dark (added up per store) and Midnight. Every payment in these screenshots is made up.</sub>

## Why

Every app store charge, every food order, every "your order is on its way" leaves a receipt in your inbox. Yet
at the end of the month you still have no idea where it all went. Filch doesn't ask you to log anything. It
picks those receipts up and turns them into a little receipt of its own, right next to your clock.

It's not a budgeting app and it doesn't touch your bank. It's a calm, honest answer to "how much did I spend
this month, and on what?"

## What it does

- **Lives in the menu bar.** Click the icon to see this month's total, every payment (date, who you paid, how
  much) and when Gmail was last checked. One click adds them up per store. Flip back through earlier months
  anytime, and watch the total count its way there.
- **Shows where it went.** Details (⇧⌘D) opens the whole month: a chart by category, every payment on one long
  receipt, and a filter for a single store. All your months wait in the sidebar; fold it away with ⌃⌘S.
- **Learns your categories.** A game filed under subscriptions? Click the category and pick another, or make your own.
  Filch moves every payment to that store, and remembers it for the next one.
- **Reads your receipts for you.** Apple's on-device model reads each receipt mail and pulls out who got paid
  and how much. Filch only trusts a total that appears in the mail exactly as read, so it won't make numbers up.
  App Store receipts show the app you paid for, not just "Apple".
- **Speaks your currency.** Paid in dollars? Each payment is converted at the official TCMB rate of the day
  you paid, and that rate is saved, so last month's total never shifts. Pick a main and a second currency
  (TRY, USD, EUR, GBP and more), and click the big number to swap them.
- **Works in the background.** Opening a month you've never looked at starts one quiet scan. Close the panel
  and it keeps going, and the totals count up as receipts land.
- **Dresses for the dark.** Light mode is warm receipt paper. Dark mode comes in two themes: Dark, macOS's own
  gray, and Midnight, a violet navy. The chart has five palettes of its own.
- **Shares nicely.** Export a month as a PNG or PDF. Email addresses, card digits and invoice numbers stay out.

**Coming next:** adding a payment by hand, automatic background sync, linking refunds to their purchases,
and a review list for receipts Filch wasn't sure about.

## A closer look

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/details-midnight.png">
  <img src="docs/screenshots/details-light.png" alt="The details window: months in the sidebar, a category chart, and the month's payments on a receipt">
</picture>
<sub>Details: the month by category, then payment by payment. Paid in dollars? The original amount sits next to the lira.</sub>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.png">
  <img src="docs/screenshots/settings-light.png" width="480" alt="Settings: dark mode theme, main and second currency, and the Gmail connection">
</picture><br>
<sub>Settings (⌘,): theme, currencies and your Gmail connection.</sub>
</p>

## Your mail stays yours

- **No server, no account.** Filch talks to Google and to the TCMB rate page, and that's it.
- **You bring the key.** Gmail access uses your own Google OAuth client
  ([5-minute setup](docs/gmail-setup.md)), with read-only access. Your mail goes from Google straight to your Mac.
- **Read on your Mac.** Receipts are read by Apple's on-device model (macOS 26+ with Apple Intelligence). No mail
  is sent to an AI service. Without the model, Filch falls back to built-in rules for Apple receipts.
- **Only what it needs.** Filch keeps the payment (date, merchant, amount, currency, category, order number, the rate
  it used) and the mail's ID, so it isn't read twice. The mail's text is dropped right after reading. The whole
  ledger is a small file in `~/Library/Application Support/Filch`.

The [privacy policy](docs/privacy.md) has the full list.

## Build it yourself

You'll need macOS 14+ and Xcode 16+ (Swift 6 toolchain). There's no Xcode project, just SwiftPM.

```sh
swift test                              # receipt checks, dedup, TCMB rates, rounding, export
./build-app.sh && open build/Filch.app  # signed with your Apple Development cert if you have one
```

Then open Settings from the gear in the panel, connect Gmail with your own client, and watch this month fill in.

| Folder | What's inside |
|---|---|
| `Sources/FilchCore` | The brains, no UI: receipt checks, the SwiftData ledger, dedup, TCMB rates |
| `Sources/Filch` | The app: menu bar panel, details window, settings, Gmail sign-in, on-device reading, export |
| [docs/](docs) | [Gmail setup](docs/gmail-setup.md), [privacy policy](docs/privacy.md), and the [plan](docs/plan.md) ([Türkçe](docs/plan.tr.md)) |
| [design/](design) | UI mocks and the app icon (SVG master) |

## License

[MIT](LICENSE). Take it, tweak it, make it yours.
