# KresMusic Pro Real-Time Stripe Webhook (Phase 2 — Cloud Run)

Node.js 22 service with no packages to install, for Google Cloud Run (scales to zero, free-tier friendly) that:
- Verifies `Stripe-Signature` (HMAC-SHA256 + 5-minute replay tolerance)
- Delivers Ed25519 `KRES-` license keys in ~1–2 seconds for `checkout.session.completed` and `checkout.session.async_payment_succeeded` (PromptPay)
- Sends the key email in the buyer's language (8 languages, the same words as `Scripts/pro-delivery`)
- Remembers sent sales and revoked orders in Firestore, so a restart sends nothing twice
- Tracks `charge.refunded` and `charge.dispute.created` and publishes a signed, PII-free `GET /revoked.json` for Phase 3

## Local Test
```bash
node --test Scripts/pro-webhook/test.mjs
```

## Deploy to Google Cloud Run (Once GCP Project Is Connected)
1. Store secrets in **Secret Manager**:
   - `SIGNING_KEY` (same 32-byte base64 seed from Apps Script)
   - `STRIPE_WEBHOOK_SECRET` (`whsec_...` from Stripe Dashboard › Webhooks)
   - `RESEND_API_KEY` (or swap `sendEmail` for Gmail API)
2. Create the database and a service account that can use only Firestore and these three secrets
   (Firestore access covers the whole GCP project, so keep this project for the webhook):
   ```bash
   PROJECT=<gcp-project-id>
   SA=kresmusic-pro-webhook@$PROJECT.iam.gserviceaccount.com
   gcloud services enable firestore.googleapis.com
   gcloud firestore databases create --location=asia-southeast1
   gcloud iam service-accounts create kresmusic-pro-webhook
   gcloud projects add-iam-policy-binding $PROJECT --member=serviceAccount:$SA --role=roles/datastore.user
   for s in SIGNING_KEY STRIPE_WEBHOOK_SECRET RESEND_API_KEY; do
     gcloud secrets add-iam-policy-binding $s --member=serviceAccount:$SA --role=roles/secretmanager.secretAccessor
   done
   ```
3. Deploy. Set `MAIL_FROM` to an address on a domain verified in Resend, and `MAIL_REPLY_TO` to where buyers'
   answers should go:
   ```bash
   gcloud run deploy kresmusic-pro-webhook \
     --source Scripts/pro-webhook \
     --region asia-southeast1 \
     --allow-unauthenticated \
     --min-instances=0 --max-instances=1 \
     --service-account=$SA \
     --set-env-vars="^|^FIRESTORE_PROJECT=$PROJECT|MAIL_FROM=KresMusic <keys@your-domain>|MAIL_REPLY_TO=you@example.com" \
     --set-secrets="SIGNING_KEY=SIGNING_KEY:latest,STRIPE_WEBHOOK_SECRET=STRIPE_WEBHOOK_SECRET:latest,RESEND_API_KEY=RESEND_API_KEY:latest"
   ```
4. In Stripe Dashboard › Developers › Webhooks, point `https://<service-url>/webhooks/stripe` to:
   - `checkout.session.completed`
   - `checkout.session.async_payment_succeeded`
   - `charge.refunded`
   - `charge.dispute.created`
5. Delete the `deliverAll` timer in the Apps Script project. Otherwise buyers get two emails.
   Sales that Apps Script delivered are not in Firestore, so refunding one does not add it to `revoked.json`.
6. Keep a **\$5/month billing budget alert** enabled on the GCP project.
