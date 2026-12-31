# OccasioNet

OccasioNet is a bilingual (Arabic RTL / French) classifieds marketplace for pre-owned items in Algeria. The mobile client is built with Flutter; Supabase provides PostgreSQL, Auth, Storage and Row Level Security.

## Phase 1: foundation

- Flutter application shell with Arabic/French language switching and light/dark themes.
- Supabase client bootstrap using build-time configuration; no secrets are committed.
- PostgreSQL migrations for profiles, verified administrator role assignment, wilayas, communes, categories and public app settings.
- Exact location seed from the approved specification: **69 wilayas and 1,541 communes**. French location names remain NULL because the source does not supply them.
- Storage buckets: public ad images and private payment proofs, with owner-scoped policies.
- Database seed integrity check and Flutter CI workflow.

## Payment policy

**Payment is manual only:** CCP and BaridiMob proof uploads. An administrator must verify payment before an ad can be published. No third-party card gateway or payment processor is configured.

## Configure Supabase

1. The existing OccasioNet Supabase project is currently paused. Restore/activate it when you are ready to apply the database migrations.
2. Apply every SQL file in `supabase/migrations/` in filename order. Review the SQL before applying it.
3. Obtain the project URL and publishable key from Supabase **Connect**. Never use a service-role/secret key in the mobile or web client.
4. Create a local `.env.json` (not committed) with:

   ```json
   {
     "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
     "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_..."
   }
   ```

5. Run:

   ```bash
   flutter create --platforms=android,ios,web --project-name occasionet .
   flutter pub get
   flutter run --dart-define-from-file=.env.json
   ```

The migrations are committed to this development branch only. They have **not** been applied to the hosted database, and the paused project has not been restored or billed.

## Checks

```bash
python3 scripts/verify_location_seed.py
flutter analyze
flutter test
flutter build apk --debug
flutter build web
```

Continue development on `feat/occasionet-phase1-foundation`. Do not merge into `main` without explicit approval.
