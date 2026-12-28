# Filch privacy policy

Last updated: 28 December 2026

Filch is a free, open-source Mac app that finds payment receipts in your Gmail, reads the receipts and card
statements you add as PDFs, and adds them up. It runs entirely on
your Mac. There is no Filch server and no Filch account, and the app has no analytics, ads or tracking. The
developer never receives your mail, your payments or anything else about you.

## What Filch reads

If you connect Gmail, Filch asks Google for one permission: read-only access (`gmail.readonly`). It can't send,
delete, move or label mail.

Google grants that permission for the whole mailbox, but Filch only uses it to search for mail whose subject looks like
a receipt, an invoice, a payment or a refund, and to open the messages it finds. It also reads your Gmail address, to show which account is
connected and to keep accounts apart.

Receipts are read on your Mac, by Apple's on-device model or by rules built into the app. No mail is sent to an AI
service.

## PDFs you add

When you add a receipt or a card statement (a PDF), Filch reads its text on your Mac. For a statement it may also
read the page image with Apple's on-device text recognition, only to restore letters missing from the PDF's text. The
file is never uploaded anywhere and Filch doesn't keep a copy of it.

## What Filch keeps, and where

Everything below stays on your Mac.

| What | Where |
|---|---|
| For each payment: merchant, date, amount, currency, category, order or invoice number, whether it's a refund, and the exchange rate used | `~/Library/Containers/com.yucesoymert.filch`, Filch's own folder |
| For each mail it has opened: your Gmail address, Gmail's ID for the message, and whether it was a receipt. This is how a mail isn't read twice | same folder |
| For a receipt whose sender Gmail couldn't confirm: the sender's address and the payment, until you add or ignore it | same folder |
| For each PDF you add: a fingerprint (hash) of a receipt file, or for each statement line its date, description and amount, and which mail it matched if it was left out. This is how a PDF isn't added twice | same folder |
| Your Google client file and the sign-in token | macOS Keychain |
| Settings, your own categories, your Gmail address, and when and which months were scanned | same folder |
| The image or PDF of a month, made when you share it | same folder, until Filch starts again |

The text of a mail or PDF is held in memory while it's read and then dropped. Filch doesn't save mail text or open mail attachments.

## Who Filch talks to

- **Google**, to sign in and to read your mail, through a Google client that you create and own.
- **The Central Bank of the Republic of Türkiye (TCMB)**, to download public exchange rates. The request says which
  day's rates are needed, and nothing about you or your payments. Like any website, TCMB sees your IP address.

Nobody else. Filch doesn't sell, share or transfer your data. A month leaves your Mac only if you share it
yourself, and then it goes where you send it. Shared images and PDFs leave out your email address and order numbers.

## Google user data

Filch's use and transfer of information received from Google APIs adheres to the
[Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
including the Limited Use requirements. Gmail data is used only to show you your own payments. It isn't used for
advertising or to train AI models, and no person other than you can read it through Filch.

## Stopping, and deleting your data

- **Disconnect Gmail:** *Settings → Gmail → Disconnect* asks Google to cancel Filch's access and deletes the client file
  and the token from your Keychain. You can also cancel it at
  [myaccount.google.com/permissions](https://myaccount.google.com/permissions).
- **Delete your payments and settings:** disconnecting keeps them. To delete them, quit Filch, choose *Go → Go to Folder*
  in Finder, enter `~/Library/Containers`, and move Filch's folder (`com.yucesoymert.filch`, which Finder may show as Filch)
  to the Trash.

There is no copy anywhere else to delete.

## Changes and questions

If this policy changes, the date at the top changes too, and
[every earlier version](https://github.com/yucesoymert/filch/commits/main/docs/privacy.md) stays public. Questions are
welcome as a [GitHub issue](https://github.com/yucesoymert/filch/issues). Issues are public, so please leave out
personal details.
