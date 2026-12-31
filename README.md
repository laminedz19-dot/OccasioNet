# OccasioNet

OccasioNet is a bilingual (Arabic RTL / French) classifieds marketplace for pre-owned items in Algeria. The mobile client is built with Flutter; Supabase provides PostgreSQL, Auth, Storage and Row Level Security.

## Phase 1: foundation

- Flutter application shell with Arabic/French language switching and light/dark themes.
- Supabase client bootstrap using build-time configuration; no secrets are committed.
- PostgreSQL migrations for profiles, verified administrator role assignment, wilayas, communes, categories and public app settings.
- Exact location seed from the approved specification: **69 wilayas and 1,541 communes**. French location names remain NULL because the source does not supply them.
- Storage buckets: public ad images and private payment proofs, with owner-scoped policies.
- Database seed integrity check and Flutter CI workflow.

## Current marketplace features\n\n- Guest browsing, account registration and sign-in.\n- Listing search, category/condition/location filters, and price/date sorting.\n- Multi-photo listing details, seller profiles, favorites and buyer/seller messaging.\n- Seller dashboard for listing statuses, editing saved drafts and deleting drafts.\n- Arabic RTL and French interfaces.\n\n## Payment policy

**Payment is manual only:** CCP and BaridiMob proof uploads. An administrator must verify payment before an ad can be published. No third-party card gateway or payment processor is configured.

## Configure Supabase

1. The OccasioNet Supabase project is active. The app now includes its public project URL and publishable key as safe client configuration defaults; optional `--dart-define` values can override them for another environment.
2. The hosted project currently reports only the migrations `20261231132751` and `20261231132812` as applied. The remaining SQL migrations in `supabase/migrations/` are not yet registered as applied.
3. Review and apply the remaining migrations in filename order before relying on all marketplace features. Do not expose a service-role/secret key in the mobile or web client.
4. Run locally:

   ```bash
   flutter create --platforms=android,ios,web --project-name occasionet .
   flutter pub get
   flutter run
   ```

The app can now initialize its Supabase client without a local `.env.json`. Database migrations have **not** been applied to the hosted project by this change.

## Checks

```bash
python3 scripts/verify_location_seed.py
flutter analyze
flutter test
flutter build apk --debug
flutter build web
```

Apply hosted database migrations only after reviewing them and receiving explicit approval. GitHub Actions validates SQL syntax, Flutter analysis, tests, Android debug APK builds and the web build on pull requests and `main`.

## Admin moderation

The Flutter administrator dashboard is available from the signed-in profile when the current account has an administrator role in `public.user_roles`. It provides queues for draft listings, user reports, and pending manual payment requests. Authorization is enforced by Supabase RLS; the client does not contain a service-role key.

The required admin-role and moderation policies are staged in the live-schema alignment migration. Do not apply that migration or any other pending migration to the hosted project until the schema has been reviewed and approved.
