# Key delivery for KresMusic Pro

After someone pays on Stripe, this sends them their key. It is a small Google Apps Script in the owner's Google account, so there is no server to rent. The buyer gets the key by email, usually within ten minutes. With the optional page (below), they also see it right after the payment. The email comes from the owner's Gmail address, and answers go there.

## Set it up once

Never put the secrets in a chat, a file of this repo or a screenshot.

1. **Make the project** at https://script.google.com: New project, name it `KresMusic Pro keys`, and replace the text of `Code.gs` with [Code.gs](Code.gs). In Project Settings, turn on "Show appsscript.json", then replace the text of that file with [appsscript.json](appsscript.json).
2. **Make a Stripe key** at https://dashboard.stripe.com/apikeys: Create restricted key, give **Checkout Sessions** the permission **Read** and leave everything else at None. It starts with `rk_live_`.
3. **Save it** in Project Settings > Script Properties under the name `STRIPE_KEY`.
4. **Run `setup`** in the editor and allow what Google asks for. It makes the signing key, sends you a sample email, and shows the public key for `ProAccess.swift` in the log.
5. **Back up `SIGNING_KEY`** from Script Properties in a password manager. Saved as `~/.kresmusic-pro/private-key`, it also lets `Scripts/pro-keys.swift new` make keys to give away.
6. **Tell buyers**: in the Payment Link, let the confirmation page say that the key comes by email.

Then buy one yourself, unlock the app with the key, and refund the payment in Stripe.

## Optional: show the key right after the payment

The emails work without this. It puts a page on the internet that anyone can open, but it shows a key only for the session number of a paid sale.

1. Deploy > New deployment > Web app, Execute as **Me**, Who has access **Anyone**. Copy the address that ends in `/exec`.
2. In the Payment Link, set the page after the payment to that address with `?session={CHECKOUT_SESSION_ID}` at the end.

After a change to `Code.gs`, choose Deploy > Manage deployments > Edit > New version. The address stays the same.

## Good to know

- Never change or delete `SIGNING_KEY` once the app is on sale. The app opens only for keys made with it.
- A free Gmail account can send 100 emails a day to people. What does not fit is sent the next day.
- A sale always gets the same key. If a buyer loses it, find the email in your Gmail's Sent folder and send it again.
- The timer looks 30 days back. If it was off for longer, raise `DAYS_TO_LOOK_BACK` in `Code.gs` and keep it below `DAYS_TO_REMEMBER`, or some buyers get the email twice.
- Google emails you when the timer fails, for example when the Stripe key was removed.
- A refund does not close the key, because the app checks keys without a network.
- The script stores delivery/view/activation logs (buyer email, language, timestamps, and pseudonymous numeric order ID — never the raw license key) for 45 days (`DAYS_TO_REMEMBER`), after which `forgetOldSales()` removes expired records. Full purchase history remains in Stripe and in your Gmail.

Test it with `node --test Scripts/pro-delivery/test.mjs`.
