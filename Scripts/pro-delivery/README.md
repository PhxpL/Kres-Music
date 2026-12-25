# Key delivery for KresMusic Pro

After someone pays on Stripe, this sends them their key. It is a small Google Apps Script in the owner's Google account, so there is no server to rent. The buyer sees the key on the page after the payment and gets it by email. The email comes from the owner's Gmail address, and answers go there.

## Set it up once

Never put the secrets in a chat, a file of this repo or a screenshot.

1. **Make the project** at https://script.google.com: New project, name it `KresMusic Pro keys`, and replace the text of `Code.gs` with [Code.gs](Code.gs). In Project Settings, turn on "Show appsscript.json", then replace the text of that file with [appsscript.json](appsscript.json).
2. **Make a Stripe key** at https://dashboard.stripe.com/apikeys: Create restricted key, give **Checkout Sessions** the permission **Read** and leave everything else at None. It starts with `rk_live_`.
3. **Save it** in Project Settings > Script Properties under the name `STRIPE_KEY`.
4. **Run `setup`** in the editor and allow what Google asks for. It makes the signing key, sends you a sample email, and shows the public key for `ProAccess.swift` in the log.
5. **Back up `SIGNING_KEY`** from Script Properties in a password manager. Saved as `~/.kresmusic-pro/private-key`, it also lets `Scripts/pro-keys.swift new` make keys to give away.
6. **Deploy it**: Deploy > New deployment > Web app, Execute as **Me**, Who has access **Anyone**. Copy the address that ends in `/exec`.
7. **Tell Stripe**: in the Payment Link, set the page after the payment to that address with `?session={CHECKOUT_SESSION_ID}` at the end.

Then buy one yourself, unlock the app with the key, and refund the payment in Stripe.

## Good to know

- Never change or delete `SIGNING_KEY` once the app is on sale. The app opens only for keys made with it.
- A free Gmail account can send 100 emails a day to people. What does not fit is sent the next day, and the page still shows the key at once.
- A sale always gets the same key. If a buyer loses it, open the `/exec` address with their session number from Stripe.
- The timer looks 30 days back. If it was off for longer, older sales need that address too.
- Google emails you when the timer fails, for example when the Stripe key was removed.
- A refund does not close the key, because the app checks keys without a network.
- After a change to `Code.gs`, choose Deploy > Manage deployments > Edit > New version. The address stays the same.
- The script stores only the numbers of sales it has sent, for 45 days. Buyers' addresses are in Stripe and in your Gmail.

Test it with `node --test Scripts/pro-delivery/test.mjs`.
