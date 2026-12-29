# Filch — macOS expense tracker product and implementation plan

**Status:** Research and implementation plan · **Date:** December 1, 2026 · **Platform priority:** macOS, then iOS  
**Product name:** Filch · **Default region:** Türkiye · **Reporting currency:** TRY

> **Decisions, December 11, 2026** (these override the text below where they differ)
> - Filch is open source under the MIT license and distributed outside the App Store (Developer ID, notarized, GitHub Releases).
> - Every version is free (December 28). There is no paid tier: **Filch Pro** below is dropped.
> - **Bring your own Google client, always.** Filch ships no OAuth client. Each user creates a Desktop OAuth client in their own Google Cloud project and drops the downloaded JSON into Filch ([setup guide](./gmail-setup.md)). Filch never needs Google's restricted-scope verification.
> - v0.1 is built with SwiftPM and a build script, no Xcode project. It runs in the App Sandbox; no auto-updater yet.
> - Target look: [`design/mocks/fis-warm-paper-vivid.png`](../design/mocks/fis-warm-paper-vivid.png). The mocks say "Fiş"; the product name is Filch.

**Brand identity.** Filch means to take something furtively, often something small. The name captures how everyday spending can quietly chip away at a balance. The masked receipt is the evidence spending leaves behind. Use **Filch** as the product name, **Filch Pro** for the paid tier, and **Filch — Receipt Tracker** as the proposed store listing title. [Cambridge Dictionary](https://dictionary.cambridge.org/dictionary/english/filch)

**Approved app icon.** The cream receipt doubles as a mask, with aligned eyes and mouth, mirrored side notches, and a symmetrical serrated edge. The square cobalt background reaches all four corners so the platform can apply its own mask. The [editable SVG](../design/icons/receipt-mask-icon-square.svg) is the master and the [1024 × 1024 PNG](../design/icons/receipt-mask-icon-square.png) is the raster export. Use a monochrome template variant for the macOS menu bar.

## 1. Product direction

Filch turns emailed payment records and manually added expenses into a local expense ledger. Clicking the receipt icon in the macOS menu bar reveals a short slip from the top of the panel. It shows the current month's total, recent transactions, the last successful scan, and a manual refresh action. A separate detail window contains the category chart, editable transactions, and monthly archive. Users can save the current receipt as a PDF or PNG and send it through the system share sheet.

The first release supports one user and an optional Gmail account. Manual entry and local receipt attachments work independently. Build a native SwiftUI macOS app with Gmail and TCMB as its only required online services. While the app is running, new emails are picked up at short intervals. End-of-day scanning, wake-up recovery, and manual refresh share the same sync path. Evaluate Gmail push in a later phase if transactions must arrive while the Mac app is closed.

| Decision | Initial choice | Revisit when |
|---|---|---|
| App foundation | SwiftUI and Swift Concurrency, macOS 14+ and later iOS 17+ | Supported devices or SDK behavior warrant a different minimum version |
| Menu bar | `MenuBarExtra` with `.window` style and a separate detail window | Switch to `NSStatusItem` and `NSPopover` if the prototype exposes problems with reveal geometry, focus, or sharing |
| Persistence | SwiftData, versioned schema, single writer, money and ledger logic in pure Swift | Consider direct SQLite if persistence or migration requirements become difficult to test and maintain |
| Gmail | Direct Gmail API, read-only, through the user's own OAuth client | Revisit only if a Filch-owned client is ever wanted (that requires restricted-scope verification) |
| Exchange rates | TCMB daily indicative foreign exchange selling rate for the transaction date | Research a separately licensed provider if a quote at the exact transaction time becomes necessary |
| Chart | Swift Charts `SectorMark` for the first prototype, with a custom SwiftUI `Shape` available | Use a custom shape if the prototype cannot draw readable patterned seams with faithful geometry |
| Export | SwiftUI export template, `ImageRenderer`, Core Graphics PDF, and `ShareLink` | Use a short summary PNG and a detailed PDF when a receipt exceeds the image-size budget |
| Distribution | Developer ID, notarized, GitHub Releases | Evaluate the Mac App Store (and App Sandbox) separately |

Apple's menu bar design guidance recommends standard menus for menu bar extras. Its SwiftUI documentation also provides a window style for richer content. Prototype the window style here because transaction rows, refresh status, and sharing belong on the same compact surface. [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) · [Menu bar design guidance](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)

## 2. First-run experience and screens

### Menu bar and receipt

- Use a small, monochrome template receipt icon. Keep the menu bar label icon-only by default. Show sync and error states within the panel and in its accessible label. This keeps the menu bar footprint steady.
- Start with a panel 350–380 pt wide. Cap its height against the screen's available space. Show the latest three to five transactions and offer the detail window for the rest. Each row has a short merchant name, date or time, and a right-aligned amount.
- Show the current month as a plain label, followed by the total. Put the last successful scan at the lower left and **Refresh** at the lower right. Use a neutral secondary **Details** button with the in-app **⇧⌘D** shortcut. Keep sharing keyboard-accessible. Open account settings separately.
- Put **Connect Gmail** at the center of onboarding. Before showing Google's consent screen, explain what the app scans and what it retains. The default import covers the current month, with an editable date range. The previous-month choice makes reviewing last month easy. Keep real emails out of distributed builds and test fixtures.
- Load local data immediately. If the account is disconnected, retain the ledger and offer **Reconnect**. Give distinct states to an empty ledger, a scan that has never run, a failed scan, and offline access. Reopening the receipt immediately after a successful sync should reuse the cached result.

### Detail window

- Use a single detail window with an integrated archive sidebar on the left and the selected month’s chart, category list, and transactions on the right. Narrow views can collapse the sidebar. Select historical months from the sidebar. Put search and sharing in the native toolbar. Provide **TRY Equivalent** and **Original Currency** views below the total. In the original-currency view, display and chart one currency at a time or show separately labeled totals.
- Selecting a transaction shows the transaction date, original amount, TRY equivalent, rate and effective date, document type, category, and a link to the source email. Open that link in Gmail's normal interface. Prototype account selection and link behavior with multiple browser accounts.
- Let users edit the category, display name, transaction date, and manual rate or TRY amount. Store user overrides separately from values extracted from the email. After a date correction, suggest a new rate while preserving a user-locked rate. Use a **Needs Review** queue for ambiguous amounts, potential duplicates, and unmatched refunds.
- Support search by merchant, category, and currency. A filtered chart and total both state their scope. Month navigation and category selection have independent view state.

### Monthly archive

- Group available months by year. Give the selected month a low-profile folder tab and a slightly different paper tone. Advance one folder at a time. Simplify the visual layering in narrower layouts.
- Show the month, transaction count, and total on each row. Flag known missing exchange rates briefly. Arrow keys move the selection and Return opens the month.
- Present completed months as live ledger views. Post late receipts to the corresponding transaction month. An exported file is a point-in-time snapshot. A new export reflects the current ledger, including corrections.

## 3. Visual design and motion

| Reference | Design application |
|---|---|
| 1 · Ticket format | Use its vertical rhythm, aligned totals, and a shallow torn-paper edge |
| 2 · Thermal printer | Reveal the paper underneath a fixed, narrow slot at the top of the panel |
| 3 · Spending ring | Center the total and show readable category values beside the chart |
| 4 · Segment ends | Add a small, original paper-fiber pattern where neighboring colors meet |
| 5 · Folder tabs | Use layered paper edges to bring the selected month forward in the archive |

**Surface and typography.** Follow macOS Light and Dark appearances using semantic system colors for window chrome, text, focus, and archive selection. Keep Warm Paper’s ivory receipt in Light and use a neutral matte receipt surface in Dark. Use the system font, strong headings, and tabular amounts. On supported versions, let native toolbar and sidebar controls adopt Liquid Glass. Keep the receipt, chart, and transaction list matte.

**Chart palette.** Use **Vivid** by default. Start with blue, coral, honey, and turquoise, and tune values separately for Light and Dark. Add **Settings → Appearance → Chart Colors → Vivid / Pastel**. Store the choice locally and keep category-to-color assignments stable across months, both palettes, and exports. Keep category labels and provide an accessible focus state.

**Ring chart.** Center the monthly net total and currency. Place names, exact amounts, and percentages beside the ring. Keep category order stable across months. Hover provides a temporary highlight. Clicking or selecting with the keyboard pins a category and updates the center value. Escape clears the selection. Draw the original paper-fiber seam from a fixed vector motif with two small notches, up to 2–3 pt deep. Adjacent segments share the same boundary path so the seam preserves the encoded angle. Use straight seams on very narrow segments and keep texture generation out of the animation loop. Give each category a label and, where useful, a dot or line motif so color carries no meaning on its own.

Calculate the ring from positive gross expenses. Show refunds separately and subtract them from the net total. For example, a 1,000 TL payment and a 200 TL refund produce a 1,000 TL gross ring and an **800 TL net** center total. If no positive spending exists, display an informative empty state. In the TRY view, exclude transactions missing an equivalent from the chart denominator and show the number omitted. Keep these transactions visible in the original-currency view.

| Motion | Target duration | Implementation |
|---|---:|---|
| Receipt opens | 240–300 ms | Reveal the paper downward through a fixed mask after the panel opens. Preserve text scale and panel height. Use zero bounce |
| Receipt closes | 140–180 ms | Reverse the direction where supported. Honor immediate system dismissal |
| Sync result | 120–180 ms | Briefly reveal new rows. Update the total directly and preserve focus |
| Chart selection | 140–180 ms | Change opacity and emphasis while keeping segment position, chart size, and window dimensions stable |
| Archive month selection | 200–240 ms | Move the selected folder forward by 8–12 pt and briefly transition its contents |
| Reduce Motion | 0–120 ms | Fade briefly or update immediately |

Start feedback on the first frame of the user action and load network data independently. A second click or Escape can interrupt the reveal. Keep the experience quiet and still at rest. Start with a SwiftUI mask and `.smooth(duration:extraBounce:)`. Use Instruments to examine panel motion at 60 Hz and verify that sync and PDF rendering leave it responsive. VoiceOver focus should follow heading → total → transactions → actions. Give the chart an accessible description and an equivalent category list. [Apple Motion](https://developer.apple.com/design/human-interface-guidelines/motion) · [SwiftUI Animation](https://developer.apple.com/documentation/swiftui/animation) · [SectorMark](https://developer.apple.com/documentation/charts/sectormark) · [AXChartDescriptorRepresentable](https://developer.apple.com/documentation/swiftui/axchartdescriptorrepresentable) · [Accessible appearance](https://developer.apple.com/documentation/swiftui/accessible-appearance)

## 4. Gmail authorization and sync

### Authorization

- The user brings their own Google Cloud project and Desktop OAuth client (see [gmail-setup.md](./gmail-setup.md)); Filch stores the client JSON in Keychain. On the Mac, use a Google Desktop OAuth client, the system browser, a random loopback port, PKCE S256, and a single-use `state`. Bind the listener to loopback only. Close it on a valid callback or timeout. Test the flow in a signed, notarized build.
- Request `gmail.readonly`. The app needs access to message bodies and relevant attachments. It requests neither write access to Gmail nor Contacts access. Google classifies the scope as restricted. Explain that the granted scope covers the mailbox and that the app limits its scan to likely receipts and stores only the fields needed by the ledger.
- Store the refresh token in Keychain and prefer an in-memory access token. Coalesce concurrent refresh requests. On `invalid_grant` or revoked access, pause sync, keep existing records available, and offer reconnection. **Disconnect** clears local credentials and revokes Google's authorization where appropriate. Make deleting imported data a separate action.
- Because every user runs their own client against their own mailbox, Filch needs no restricted-scope review. Google issues seven-day refresh tokens to External clients in Testing mode, so the setup guide uses Google's Personal mode instead: no seven-day limit, no "unverified app" warning, and only the account that made the client can sign in. [Personal mode](https://support.google.com/cloud/answer/15544987) · [Google Desktop OAuth](https://developers.google.com/identity/protocols/oauth2/native-app) · [OAuth token lifetime](https://developers.google.com/identity/protocols/oauth2#expiration) · [Gmail scopes](https://developers.google.com/workspace/gmail/api/auth/scopes) · [Restricted-scope verification](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification) · [Google Workspace data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy)

### Scan triggers

| Trigger | Proposed default | Expected behavior |
|---|---|---|
| First run | Selected month or date range | Page through a focused Gmail search, process candidates, and show an import summary |
| Manual refresh | Menu button and in-app ⌘R | Join an active run or start incremental sync immediately |
| Periodic scan | About every 10 minutes while the app is running | Use a lightweight Gmail history query. Allow the interval to be adjusted |
| End of day | 22:30 Europe/Istanbul | Run a daily catch-up. If the Mac sleeps or the network is unavailable, resume at the first suitable opportunity |
| Wake or relaunch | When the last successful scan is stale | Process outstanding messages and revisit earlier transactions with missing exchange rates |
| Server push · later | Gmail watch → Pub/Sub | Trigger sync from notifications and recover from missed notifications through periodic checks |

A local scan can run late when the Mac is asleep, the user is logged out, or the app has quit. Offer **Open at Login** via `SMAppService.mainApp`. Use the AppKit wake notification to trigger a catch-up. Calculate schedule boundaries with `Calendar` and the configured IANA time zone. Record the last successful run separately. To search on Turkish calendar boundaries, send Unix seconds to Gmail for the date range. [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice) · [macOS wake notification](https://developer.apple.com/documentation/appkit/nsworkspace/didwakenotification) · [Gmail search and time zones](https://developers.google.com/workspace/gmail/api/guides/filtering)

**Sync algorithm**

1. Run one `SyncCoordinator` task per account. Immediately before the first import, capture the mailbox's current history ID from the Gmail profile. Page through `messages.list` for the selected date range and fetch candidate messages. Then drain `history.list` from the captured ID to catch changes that arrived during the import.
2. Start later runs from the last committed `historyId`. Treat it as an opaque string and preserve it without JavaScript number conversion. Process `messagesAdded` and relevant changes to any receipt label the user opts into. Exclude spam, trash, and sent mail. Include archived incoming receipts and receipts in Updates.
3. Use subjects, senders, and labels to select candidates. Fetch bodies for recognized merchant templates or strong receipt signals. Read an attachment only when it contains a necessary field unavailable elsewhere, has a supported MIME type, and fits the configured size budget. Send insufficient evidence to the review queue.
4. Persist each message's outcome and source identifier. Advance the cursor only after all pages have durable outcomes. After an interruption, replay the window safely using unique keys. An inaccessible message either gets a persistent retry job or prevents the cursor from advancing.
5. On a history 404, Gmail recommends a full sync. Rebuild the app's relevant scope by querying from the last verified time watermark with a safety overlap. If there is no watermark, fall back to the selected import scope. Capture a fresh history ID and drain new events around the recovery scan.
6. Apply bounded exponential backoff with jitter and honor `Retry-After` for 429s and transient failures. Cancel the old run when switching or disconnecting accounts and verify that its writes cannot go to the new account. Show counts for new entries, merged records, and items needing review. [Gmail sync guide](https://developers.google.com/workspace/gmail/api/guides/sync) · [History API](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.history/list) · [List Gmail messages](https://developers.google.com/workspace/gmail/api/guides/list-messages)

**Near-real-time option.** Google recommends polling for installed apps on user-owned devices. If the product needs ingestion while the Mac is closed, evaluate Gmail `watch`, Cloud Pub/Sub, an authenticated webhook, and a queue. The notification signals a mailbox change. Read Gmail history to find the affected messages. Renew `watch` at least every seven days. Google recommends daily renewal. Retain periodic recovery because notifications can be delayed or dropped. Move to this design when unattended ingestion or faster cross-device updates justify the extra service and authorization work. [Gmail push guide](https://developers.google.com/workspace/gmail/api/guides/push)

## 5. Document parsing, data integrity, and exchange rates

### Parsing and matching

- Implement initial templates for **Apple, PayTR, Amazon Türkiye, Cloudflare, and Stripe-format receipts**. Evaluate the sender and document structure together. Classify invoices, orders, completed payments, payment failures, refunds, and promotions as distinct document types.
- Prefer useful plain text, then offline HTML text extraction, then a relevant PDF attachment. Treat text and HTML within the same message as versions of one document. Keep remote images and tracking pixels unloaded. Use PDFKit for text extraction. Evaluate local Vision OCR later for scanned documents and route uncertain results to review.
- Post reliably confirmed payments automatically. Keep order confirmations **Pending** until corroborated by payment evidence or confirmed by the user. Exclude canceled orders, suspensions, failed renewals, and promotions from totals. Distinguish gross totals from tax, subtotals, and advertised plan prices. Check line sums and represent shipping or tax independently when relevant.
- Deduplicate source messages by `(accountID, gmailMessageID)`. Reconcile transactions using merchant, payment/order/invoice identifier, and document type. Merge PayTR and merchant receipts only with a reliable order reference or other corroboration. Matching merchant, date, and amount alone should produce a review suggestion. Keep same-price in-app purchases with distinct IDs as separate entries. For Amazon split shipments, store the order total once and link the shipment messages as evidence. Record refunds as separate negative entries and link them to the original purchase when possible.
- Prefer payment receipts, then paid invoices, then order records as evidence. Record the source, date, and parser version for financial values. Keep user corrections ahead of merchant category rules. Merges can be undone, and users can inspect the source emails associated with each entry.

### Transaction-date exchange rates

**Proposed default:** Use the TCMB indicative **foreign exchange selling rate** published for the transaction date. This produces a reference TRY equivalent. If a bank receipt clearly shows the actual TRY amount charged, use that amount in the reporting total and retain the original amount, reference equivalent, and actual charge as separate fields. Use the verified payment date first, then the document date, then Gmail's internal timestamp. Flag a date derived solely from the email timestamp as lower-confidence. Resolve the transaction day in Europe/Istanbul.

| Situation | Rule | UI treatment |
|---|---|---|
| Original currency is TRY | Keep the amount as-is | Show original amount |
| Foreign-currency rate available for transaction day | Use that day's TCMB foreign exchange selling rate | Show original amount, TRY equivalent, and effective rate date |
| Today's rate is still pending | Use the last published rate provisionally or leave the equivalent pending. Finalize when today's rate appears | **Provisional rate** |
| Weekend, holiday, or half-day | Use the previous published business day's rate | **Previous business day rate**, with date |
| Network or provider error | Record the purchase and resolve its rate later. Preserve finalized historical rates | **Rate pending** |
| Actual bank amount or manual value available | Give priority to the user-approved value | **Bank amount** or **Manual rate** |
| Refund | Use the rate for the refund date or the actual TRY refund where available | Show the original purchase and the refund as separate records |

Normalize the rate to `TRY per 1 unit of foreign currency`. Divide by 100 for a TCMB quote expressed per 100 units. Use `Decimal` for money and rates. Store original amounts using the ISO 4217 currency code and minor-unit scale. Round the TRY equivalent to kuruş per transaction and sum the stored amounts. Choose and test one explicit rounding rule. Floating-point values are limited to rendering geometry. Cache quotes by provider, currency, rate type, and effective date. Finalized quotes should remain stable on subsequent scans. A quote record contains requested and effective dates, rate type and value, source, fetch time, and provisional status.

TCMB documents that it publishes indicative rates at 15:30 on business days and sets no rate on weekends, public holidays, or half-days. The primary candidate is TCMB's dated indicative data. The official XML endpoint timed out during research. Validate live and historical endpoints, publication delays, quotes expressed per 100 units, missing selling rates, and terms of use in the first technical spike. EVDS is an alternative after checking access and the date semantics of the specific series. TCMB's FAQ describes a previous-business-day convention for the relevant EVDS market data. Keep the rate's effective date explicit when an earlier observation is used. [TCMB indicative rates](https://www.tcmb.gov.tr/wps/wcm/connect/TR/TCMB%20TR/Main%20Menu/Temel%20Faaliyetler/Doviz%20Efektif/Doviz%20ve%20Efektif%20Piyasalari/Gosterge%20Niteligindeki%20Kurlar) · [TCMB FAQ](https://www.tcmb.gov.tr/wps/wcm/connect/bab69efb-d66c-45b5-91c6-1533886acd6e/GenelAg-SSS.pdf?CACHE=NONE&CONTENTCACHE=NONE&MOD=AJPERES&attachment=true#page=20) · [EVDS user guide](https://evds3.tcmb.gov.tr/igmevdsms-dis/documents/showDocument?docId=3#page=1)

## 6. Application architecture

| Component | Responsibility |
|---|---|
| MacApp | Menu bar entry point, window and focus management, settings, launch at login, and wake handling |
| LedgerCore | Pure Swift money values, local dates, state transitions, categories, and aggregation rules |
| GmailImport | OAuth, URLSession client, incremental sync, MIME handling, and document parsing |
| ExchangeRates | Date-based `RateProvider`, TCMB adapter, quote cache, and provisional-rate resolution |
| LedgerStore | Versioned SwiftData schema, single writer, durable transaction and cursor persistence, and portable queries |
| ReceiptsUI | Receipt, chart, transaction list, archive, and export templates |
| iOSApp · later | iOS navigation, authorization adapter, sharing, and background triggers |

The core models are `ConnectedAccount`, `MailSource`, `LedgerEntry`, `LineItem`, `RateSnapshot`, `SyncState`, and `UserEdit`. A transaction can link to several source documents. A document can represent multiple line items. Keep persisted objects separate from presentation models. Run ingestion and file operations away from the main thread where possible. Keep SwiftUI updates and `ImageRenderer` on their required actor. All windows read the same ledger. Version the schema from V1 and exercise migration in tests. [SwiftData SchemaMigrationPlan](https://developer.apple.com/documentation/swiftdata/schemamigrationplan)

Store source IDs, dates, merchants, amounts, categories, and the minimum supporting fields in the app container. Discard full message bodies and attachments after processing by default. Retain the message ID for a source link. Keep subjects, addresses, card details, amounts, and tokens out of diagnostic logs. V1 uses local parsing. Use synthetic or irreversibly anonymized templates in integration tests. If the App Sandbox is adopted later, verify outbound HTTPS, the OAuth loopback listener and writing to user-selected destinations. Test distribution using a signed, notarized build. [macOS App Sandbox](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox) · [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 7. PDF, PNG, and sharing

- **Share** prepares an immutable snapshot of the selected day, month, or transaction. The preview shows its scope, currency, and privacy options. The user chooses the system share destination.
- **PNG:** Render a vertical receipt with a light paper surface, stable typography, and approximately 2× pixel scale. Use it for the current receipt or a monthly summary. Offer a paginated PDF for long transaction lists. Set a bitmap memory limit and provide a retry path if rendering fails.
- **PDF:** Use A4 portrait for the detailed report, with page numbers and repeating table headers. Break pages between transactions. The short receipt can fit on one page. Use `ImageRenderer` and a Core Graphics PDF context for SwiftUI text and shapes. Check selectable text, Turkish characters, and amount alignment in the prototype.
- Leave the email address, card ending, invoice number, source message link, and billing address out of shared files by default. Let the user include fields when needed. Keep the temporary file available for the share operation and remove expired files on a later launch. Use names without personal details, such as `Filch-2026-11.pdf`.
- On macOS, use `fileExporter` or `NSSavePanel` for saving. Use `ShareLink` or an AppKit sharing picker. If invoking the system share UI dismisses the menu bar panel too early, move the preview and share action to the detail window. [ImageRenderer](https://developer.apple.com/documentation/swiftui/imagerenderer) · [ShareLink](https://developer.apple.com/documentation/swiftui/sharelink) · [FileRepresentation](https://developer.apple.com/documentation/coretransferable/filerepresentation)

## 8. iOS follow-up

Use **Overview**, **Transactions**, and **Archive** as the main iOS destinations. Reveal the receipt briefly from the summary at the top of the screen. Share chart rendering, category list, data logic, and export templates. The iOS layer handles touch target sizes, Dynamic Type, native sharing, and Google's supported iOS OAuth client flow. The macOS loopback redirect stays on macOS. The first iOS release refreshes on launch and on demand. `BGAppRefreshTask` may provide additional refreshes when the system schedules them. `earliestBeginDate` offers no exact start-time guarantee.

Initially, the Mac and iPhone can read the same Gmail account independently. Sharing user corrections across devices is a separate product decision. Before introducing iCloud or a backend, identify the fields derived from Gmail, check Google's data policy, and design deletion handling, merge conflicts, and offline behavior. Existing shared Swift packages can support both platforms while this decision remains open. [Google native OAuth](https://developers.google.com/identity/protocols/oauth2/native-app) · [Apple background task scheduling](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate)

## 9. Manual entry and Pro receipt scanning

| Workflow | Base | Pro |
|---|---|---|
| **Add Expense** | Enter an expense or refund by hand, including offline and without Gmail | Same |
| **Attach a Receipt** | Add a PDF or image to a new or existing transaction. The attachment stays on the device | Same |
| **Scan with AI** | | Upload a selected receipt to Claude Haiku, extract its fields, and create a transaction after a short review. An opt-in auto-save mode can follow once validated |

### Manual entry and attachment

- Put **Add Expense** in the receipt popover’s actions and the detail window’s toolbar. Open the same compact form from an app-local **⌘N** command. On iOS, expose it through a native add action. Keyboard flow starts at amount and continues through merchant, category, date, and Save.
- Default the date to today in the reporting time zone and the currency to TRY. Require a positive amount, currency, and date for an expense. Provide a separate **Refund** type with positive input and negative reporting effect. Merchant, category, note, and receipt attachment are optional. Show missing category as **Uncategorized**. Saving posts the transaction to the matching month and uses the same exchange-rate pipeline as Gmail entries.
- Allow PDF, PNG, and JPEG via file picker and drag-and-drop on Mac. Transfer the selected file into the local app container. Keep original and working preview distinct, validate file type and size, and remove unreferenced files after deletion. A stored receipt can be attached later or removed independently. Users can also share a local receipt into the iOS app in a later release.
- Show **Manual** or **Receipt scan** as transaction provenance. Compare new records with existing Gmail and manual records using document or transaction reference, date, currency, and amount. When the match is ambiguous, offer to attach to the existing record. Different purchases with the same amount remain separate. Repeat scans of the same file or retries of the same job must be idempotent.
- Validate amounts using the local decimal format. Keep drafts on cancellation of the AI step or network failure. Protect edits against concurrent Gmail sync. Manual entry and local attachment remain usable after Pro expires, as do previously posted transactions.

### Pro pipeline and unit economics

1. **Choose and preview.** Select a single image or PDF and preview the pages. Explain that **Scan with AI** sends the chosen document or visible extract to Anthropic. Keep this flow separate from Gmail ingestion. Limit the first release to one receipt per scan and enforce a conservative page and file-size budget. Provide crop or redaction before sending when it preserves the document fields needed for posting.
2. **Extract.** Use the Anthropic Messages API with a pinned Claude Haiku version. Haiku 4.5 is the starting candidate. Return schema-valid structured output with merchant or payee, payment date, amount, ISO 4217 currency, transaction type, and reference when present. Missing fields stay null. Treat document text as data. Run extraction without tools or external links and allowlist output fields.
3. **Validate and post.** Verify totals, date, and currency locally. A schema-valid result can still contain a wrong value. Highlight uncertainty at the field level, show source evidence beside the form, and apply the shared duplicate check. Initially require **Save Expense**. For later opt-in auto-save, require calibrated extraction quality, all required fields, internally consistent evidence, and no unresolved duplicate or currency/rate ambiguity. Send other results to review and provide Undo for auto-saved items.
4. **Authorize and meter.** A minimal Pro backend verifies entitlement and signs requests to Anthropic using a server-side API key. Do not distribute that key in the app. Meter actual input and output usage per successful or billable attempt. Deduplicate requests with a per-account job key, cap retries, and enforce per-user allowances and a global spend ceiling. Warn before the scan allowance is exhausted. Keep local manual entry available if upload fails or quota runs out.
5. **Set Pro pricing after measurement.** Measure image and PDF samples separately across document sizes. Calculate model cost from input and output tokens at the published rates, then add retry, hosting, and applicable billing costs. Use median and 95th-percentile cost per processed receipt to choose an included allowance and a sustainable subscription price. Keep the model version, quota, and price configurable. No subscription price is committed at this stage.
6. **Minimize retention.** Keep document contents, extracted details, and filenames out of request logs. Use short-lived uploads and delete intermediary files as soon as processing finishes. Review Anthropic’s API retention for the selected endpoint and account, make it visible before transfer, and omit the Files API from the initial flow. The local attachment is controlled separately by the user. [Claude Haiku 4.5 and API pricing](https://platform.claude.com/docs/en/models/haiku-4-5/overview) · [PDF support](https://platform.claude.com/docs/en/build-with-claude/pdf-support) · [Claude release notes for structured outputs](https://platform.claude.com/docs/en/release-notes/overview) · [Anthropic API data retention](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)

## 10. Delivery sequence and acceptance criteria

| Phase | Work | Exit criteria |
|---|---|---|
| 0 · Technical spikes | Gmail OAuth callback in a signed build, one test-message read, TCMB live and historical rate samples, menu bar behavior across displays, and PDF/PNG experiments | Each risk has a working proof of concept or a selected fallback |
| 1 · End-to-end prototype | Apple receipt → source deduplication → FX rate → local ledger → menu bar receipt → PDF | Reimporting one email produces a single entry. Distinct same-day purchase IDs remain separate. Source and TRY calculation are inspectable |
| 2 · Automation and correctness | Manual entry and local receipt attachments, additional merchants, end-of-day catch-up, incremental cursor, 404 recovery, duplicate and refund handling, review queue, and user corrections | Offline use, sleep, and restart tests recover without missing or duplicated entries |
| 3 · Interface and personal beta | Detailed ring and seam pattern, archive, sharing, VoiceOver, Reduce Motion, and dark mode | Core daily flows work using only the keyboard. One-page and multipage exports pass inspection |
| 3b · Pro receipt scan | Haiku extraction, review, entitlement, metering, and per-receipt cost benchmark | One upload creates at most one transaction. Ambiguous values remain editable. Manual entry works without Pro |
| 4 · iOS | Shared models and views, a separate OAuth flow, and launch and manual refresh | The same fixture ledger produces the same rates and totals on both platforms |
| 5 · Optional expansion | Public distribution, Gmail push, and sync for corrections | Permitted use and distribution requirements are verified. Polling recovers when push is interrupted |

**Test matrix**

- **Money:** `₺1.007,98`, `$43.21`, a zero-cost invoice, mixed USD and TRY on a document, a rate quoted per 100 units, tax and shipping, a partial refund, a late receipt for a previous month, a midnight boundary, a holiday, and a rate that has yet to publish.
- **Sync:** Double import, multiple documents for one purchase, distinct purchases at the same price, 404, 429, partial network failure, revoked tokens, app termination during a write, account switch, wake, and time-zone change.
- **Interface:** Light and dark appearance, contrast, VoiceOver, keyboard-only use, Reduce Motion, notched displays, multiple monitor placements, large amounts, long merchant names, and dense and empty months.
- **Receipt entry:** Offline save and attachment, duplicate file, a Gmail match, invalid amount, canceled upload, Pro expiration, masked image, ambiguous currency, and quota exhaustion.
- **Export:** PNG scale, canceled sharing, repeated headers on long PDFs, Turkish characters, default omission of private fields, and opening an older month after the source email has been removed.
- **Performance:** Target a locally populated panel appearing in under 150 ms on a 60 Hz display. Keep initial import work outside the opening animation path. Measure search and archive performance with 24 months of sample data, the first sync after wake, and memory use on long PDF exports.

**First three technical spikes.** Test Gmail authorization in the signed Mac app. Verify that the date on the TCMB quote matches the date used by the ledger. Then test receipt reveal and system sharing on a multi-display Mac. Use these results to confirm the core data and interface choices for the macOS MVP.
