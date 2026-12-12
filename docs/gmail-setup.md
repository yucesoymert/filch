# Connect Gmail to Filch

Filch reads payment receipts from your Gmail **read-only**. It ships without its own Google sign-in client: you
create one in your own Google account, once, in about five minutes. Your mail goes straight from Google to your
Mac. No Filch server is involved and nobody else's client touches your mailbox.

Filch works without Gmail too: manual entries and local receipt files don't need any of this.

## Steps

1. **Create a project.** Open [console.cloud.google.com](https://console.cloud.google.com), sign in with the
   Google account whose mail you want to scan, and create a project named `Filch`.
2. **Enable the Gmail API.** In that project: *APIs & Services → Library → Gmail API → Enable*.
3. **Set up the consent screen.** *Google Auth Platform → Get started* (older consoles: *APIs & Services → OAuth
   consent screen*):
   - App name `Filch`, your own address as support email and contact, audience **External**. Accept Google's
     user data policy and click **Create**.
   - Under *Audience → Test users*, click **Add users**, add your own Gmail address and **Save**. The app starts in
     *Testing* mode, and only test users can sign in.
   - You don't need to submit anything for verification. When you connect, Google shows a "Google hasn't verified
     this app" warning. It's your own app, so choose *Advanced → Go to Filch*.
4. **Create the client.** *Google Auth Platform → Clients → Create client*, application type **Desktop app**, name
   `Filch`. Click **Download JSON** right away: Google won't show the secret again once you close that dialog.
5. **Give it to Filch.** In Filch: *Settings → Gmail*. Drop the downloaded `client_secret_….json` there, then click
   **Connect**. Your browser opens Google's consent screen. Allow read-only Gmail access, and you're done.

### Testing mode signs you out every 7 days

In *Testing* mode Google expires the sign-in after 7 days, and Filch asks you to connect again. To stop that, move
the app to production: *Branding* needs an **Application home page** and an **Application privacy policy link**
before *Audience → Publish app* turns on. You can use this repository's:

- Home page: `https://github.com/yucesoymert/filch`
- Privacy policy: `https://github.com/yucesoymert/filch/blob/main/docs/privacy.md`

Then connect once more in Filch, so the new sign-in isn't a 7-day one.
<!-- ponytail: the production path isn't verified yet (the links exist now; nobody has pressed Publish); Testing is. -->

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
