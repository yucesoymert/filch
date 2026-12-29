# Connect Gmail to Filch

Filch reads payment receipts from your Gmail **read-only**. It ships without its own Google sign-in client: you
create one in your own Google account, once, in about five minutes. Your mail goes straight from Google to your
Mac. No Filch server is involved and nobody else's client touches your mailbox.

Filch works without Gmail too: card statements and PDF receipts don't need any of this.

## Steps

1. **Open Google's setup for personal use.** Go to
   [console.cloud.google.com/auth/overview/personal](https://console.cloud.google.com/auth/overview/personal) and sign
   in with the Google account whose mail you want to scan. The client you make here works for that account only.
2. **Create the client.** Let Google create a new project; the name it suggests is fine. Choose **Desktop app** as the
   application type, leave the box about an AI-powered agent empty, accept Google's terms and click **Continue**.
3. **Click Download JSON** right away: Google won't show the secret again once you close that dialog. Treat the file
   like a password.
4. **Enable the Gmail API.** Open the [Gmail API page](https://console.cloud.google.com/apis/library/gmail.googleapis.com),
   check that your new project is selected at the top, and click **Enable**.
5. **Give it to Filch.** In Filch: *Settings → Gmail*. Drop the downloaded `client_secret_….json` there, then click
   **Connect Gmail…** and your browser opens Google's consent screen. Choose the same account, tick the box for
   reading your email if there is one, and allow access. You're done.

This is Google's *Personal mode*. Its clients need no verification, and Google says their sign-in doesn't run out after
7 days.
<!-- ponytail: connected this way on 2026-12-29; whether it outlives 7 days is Google's word until 2027-01-06. -->

## If something goes wrong

- **"This is a Web application client"**: the client has the wrong type. Create another one and choose **Desktop app**.
- **"Gmail request failed (HTTP 403)"**: the Gmail API is off in your new project (step 4), or the box on the consent
  screen was left empty (step 5). Fix it and connect again.
- **Google says `client_user_mismatch`**: you chose another account than the one that made the client.
- **Filch asks you to connect again every 7 days**: your client is from an older kind of project in *Testing* mode,
  which can't be switched. In Filch, click *Settings → Gmail → Disconnect* (your entries stay), then start at step 1.
- **A work or school account**: your organization's administrator may have to allow access to Gmail first.

## What Filch does with access

- Scope: `gmail.readonly`. Filch can't send, delete, archive or label mail.
- It searches for likely receipts only and keeps the fields the ledger needs, such as date, merchant and amount.
  Mail text is dropped after reading, and attachments aren't opened. The [privacy policy](privacy.md) lists
  everything Filch keeps, and where.
- The client JSON and your refresh token are stored in the macOS Keychain.
- *Settings → Gmail → Disconnect* revokes Filch's access and deletes the stored credentials. Deleting imported
  entries is a separate action.
- You can also revoke access at any time at
  [myaccount.google.com/permissions](https://myaccount.google.com/permissions).
