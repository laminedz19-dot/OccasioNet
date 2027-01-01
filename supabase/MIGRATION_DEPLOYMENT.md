# Supabase migration deployment notes

## Important: do not run `supabase db push` blindly

A read-only inspection of the linked OccasioNet project found that its remote migration history currently records only:

- `20261231132751_catalog_public_read_policies`
- `20261231132812_tighten_listing_and_profile_rls`

The live database already contains a manually provisioned `listings`, `profiles`, and `payment_requests` schema. It does not yet contain several tables/functions used by the Flutter app, including listing favorites, listing conversations/messages, public seller profile RPC, and admin roles.

The earlier `20261227...` migration files describe a historical schema and include an older `ads` model. They must not be blindly replayed against the current live project.

## Staged migration sequence

After the baseline/history is reconciled and backed up, the intended follow-on sequence is:

1. `20261231143000_secure_listing_drafts_and_images.sql`
2. `20261231160000_listing_favorites.sql`
3. `20261231170000_listing_messaging.sql`
4. `20261231180000_public_seller_profile.sql` (uses the deployed `profiles.full_name` column)
5. `20270101000000_live_schema_alignment.sql`
6. `20270101000100_listing_reports.sql`
7. `20270101000200_listing_message_read_receipts.sql`
8. `20270101000300_in_app_notifications.sql`
9. `20270101000400_payment_proof_storage.sql`
10. `20270101000500_seller_listing_lifecycle.sql`
11. `20270101000600_listing_reviews.sql`
12. `20270101000700_user_blocks.sql`
13. `20270101000800_user_ban_enforcement.sql`
14. `20270101000900_consume_payment_on_listing_publish.sql`
15. `20270101001000_admin_atomic_moderation.sql`
16. `20270101001100_conversation_block_status.sql`
17. `20270101001200_allow_owner_orphan_image_cleanup.sql`

This list is a proposed order, not an authorization to deploy.

## Required deployment procedure

1. Take a database backup and export the current schema.
2. Compare the historical migration files with the live schema. Confirm exactly which historical effects already exist and which do not.
3. Reconcile the Supabase migration history only for changes confirmed to exist; do not mark missing schema changes as applied.
4. Review the staged migrations and run them against a disposable Supabase project or restored backup first.
5. Verify RLS with at least two ordinary users and one administrator, including listing creation/moderation, messages, favorites, payment proof access, reports, blocking and account suspension.
6. Only then apply the approved migrations to the production project.

No migration in this repository has been applied to the hosted Supabase project by this work.

## Additional release security setting

The Supabase security advisor also reports that leaked-password protection is disabled. Enable Supabase Auth's leaked-password protection before public release. This is a hosted Auth configuration setting, not a database migration, and has intentionally not been changed by this repository work.
