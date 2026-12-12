<p align="center"><img src="design/icons/receipt-mask-icon-square.png" width="96" alt="Filch icon"></p>

<h1 align="center">Filch</h1>

<p align="center"><b>Your spending, as a receipt in the menu bar.</b><br>
A macOS app that turns the payment receipts in your Gmail, plus anything you add by hand, into a local expense
ledger, converted to TRY at the official TCMB rate of the day.</p>

> **Status: early development.** Receipts import from Gmail into a local ledger with TCMB rates, read by Apple's on-device model; the panel and PDF/PNG export read from it. More merchants and background sync are next. Nothing to download yet. See the [plan](docs/plan.md) for the roadmap.

![Filch design target, light and dark](design/mocks/fis-warm-paper-vivid.png)
<sub>Design target (amounts blurred). The mock's working title was "Fiş".</sub>

## What it will do

- **Menu bar receipt:** this month's total, the last few payments, when Gmail was last scanned, and a refresh button.
- **Details window:** a category donut, an editable transaction list, and a month-by-month archive.
- **Gmail import:** read-only, deduplicated. Any merchant: Apple's on-device model reads each receipt, and a total
  is accepted only if it appears in the mail exactly as read. Refunds are tracked separately.
- **Currency:** foreign-currency payments are converted with the TCMB indicative selling rate for the payment day.
  Holidays and weekends fall back to the previous business day, and the rate used is always shown.
- **Manual entries and receipt files** work offline, with or without Gmail.
- **Export** a month as PDF or PNG. Email addresses, card digits and invoice numbers are left out by default.

## Privacy

Everything stays on your Mac. Filch has no server and no account. Gmail access goes through **your own** Google
OAuth client ([5-minute setup](docs/gmail-setup.md)), so your mail travels only between Google and your Mac. Receipts are read on the Mac by Apple's on-device model
(macOS 26+ with Apple Intelligence); without it Filch falls back to built-in rules for Apple receipts.

## Build

Requires macOS 14+ and Xcode 16+ (Swift 6 toolchain). No Xcode project: plain SwiftPM.

```sh
swift test                              # parsers, dedup, TCMB rates, rounding, PDF export
./build-app.sh && open build/Filch.app  # menu bar app, signed with your Apple Development cert if present
```

| Target | What |
|---|---|
| `Sources/FilchCore` | Ledger logic, no UI: mail → receipt parsing, SwiftData ledger (versioned), dedup, TCMB rates |
| `Sources/Filch` | The app: menu bar receipt panel, settings, Gmail sign-in with your own client, PDF/PNG export |

## Repository

| Path | What |
|---|---|
| [docs/plan.md](docs/plan.md) · [plan.tr.md](docs/plan.tr.md) | Product and implementation plan (EN / TR) |
| [docs/gmail-setup.md](docs/gmail-setup.md) | Connect your own Google client |
| [design/mocks/](design/mocks) | UI explorations. `fis-warm-paper-vivid.png` is the target |
| [design/icons/](design/icons) | App icon master (SVG) and earlier explorations |

## License

[MIT](LICENSE)
