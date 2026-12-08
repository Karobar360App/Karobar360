# Karobar360 Commercial Strategy

## Positioning

Karobar360 aims to help small wholesalers and retailers replace paper registers with practical stock and accounting workflows that remain usable during connectivity interruptions. The initial product context is Saeed Traders in Pakistan. The product promise depends on accurate, exportable records and clear provisional-versus-validated status, not on an AI label.

## Initial customer and value hypothesis

The first discovery cohort should be owner-operated Pakistani wholesalers/distributors and their shop customers who currently track purchases, deliveries, khata and cash in paper registers or disconnected tools. Validate the workflow, language, device, printing and support needs through interviews and observed pilots before setting a price or claiming measurable savings.

The differentiated value to validate is one connected flow from supplier receipt and moving-average stock cost through customer-specific pricing, delivery, invoice, collection and reconciliation, with Urdu/English entry and offline continuity.

## MVP boundary

The MVP gate is not met by the current local app alone. It requires a real identity and tenant-isolated authoritative service, secure backup/restore, validated sync and conflict handling, operational monitoring, support process, migration/export path and production security/privacy review. The current FR-03–FR-16 workflows are a strong local foundation, but pending records are not server-confirmed and multi-device correctness is not assured.

Keep AI, OCR, voice, storefront, payment processing, automated WhatsApp and subscription billing out of the initial commercial promise until each has real integrations, consent, security/cost controls and acceptance evidence. Roadmap completion must not be implied by a UI mock or interface boundary.

## Packaging and revenue hypotheses

- Explore a simple per-business plan and a larger multi-branch tier only after customer interviews establish willingness to pay and support cost.
- Consider a time-limited evaluation only when identity, abuse controls, cancellation, export and support are ready.
- Publish taxes, billing cadence, limits, data retention, cancellation and downgrade behavior before charging.
- Keep the core data model independent of a billing vendor. Entitlements should be enforced by the server; never delete business data on downgrade or trial expiry.
- Do not activate a paid API, cloud product, messaging provider, payment gateway or subscription provider without explicit business approval.

## Distribution and support

Begin with a small, invited pilot in one validated operating context after MVP release gates pass. Provide onboarding, data import review, user training, a support contact, incident escalation and a documented export/exit path. Broader Play Store/web distribution follows device QA, privacy disclosures, signing and release review.

## Trust and data principles

- The business owns its records and can export them in documented formats.
- Explain local pending, server accepted, rejected and conflict states in plain language.
- Use least-privilege access; never use customer data to train or query external models without explicit informed consent and reviewed terms.
- Every reported business metric is traceable to a date range and actual source records; estimates are labeled.
- No fabricated testimonials, customer counts, savings claims, health scores or AI output.

## Open commercial decisions

Validate target segment and device mix, data hosting region, onboarding/import service, support hours, pricing/limits, taxes/invoicing, privacy jurisdiction, retention, business continuity objectives, payment/messaging providers, storefront responsibility, and the acceptable offline conflict policy. These decisions belong to the business owner and legal/accounting advisors, not to unverified code defaults.
