# KresMusic Pro Real-Time Stripe Webhook (Phase 2 — Cloud Run)

Zero-dependency Node.js 22 service for Google Cloud Run (scales to zero, free-tier friendly) that:
- Verifies `Stripe-Signature` (HMAC-SHA256 + 5-minute replay tolerance)
- Delivers Ed25519 `KRES-` license keys in ~1–2 seconds for `checkout.session.completed` and `checkout.session.async_payment_succeeded` (PromptPay)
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
2. Deploy:
   ```bash
   gcloud run deploy kresmusic-pro-webhook \
     --source Scripts/pro-webhook \
     --region asia-southeast1 \
     --allow-unauthenticated \
     --min-instances=0 --max-instances=1 \
     --set-secrets="SIGNING_KEY=SIGNING_KEY:latest,STRIPE_WEBHOOK_SECRET=STRIPE_WEBHOOK_SECRET:latest,RESEND_API_KEY=RESEND_API_KEY:latest"
   ```
3. In Stripe Dashboard › Developers › Webhooks, point `https://<service-url>/webhooks/stripe` to:
   - `checkout.session.completed`
   - `checkout.session.async_payment_succeeded`
   - `charge.refunded`
   - `charge.dispute.created`
4. Keep a **\$5/month billing budget alert** enabled on the GCP project.
