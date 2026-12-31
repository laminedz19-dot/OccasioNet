abstract final class AppConfig {
  // Supabase publishable keys are intended for use in public client apps.
  // Keep service-role/secret keys out of Flutter builds and source control.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://oxdsyhvsntmvzeouqvrr.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_0gWwy5zL60b9SyyEfs-dfA_MNnF1xUW',
  );

  static bool get hasSupabaseConfiguration =>
      supabaseUrl.startsWith('https://') &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.contains('REPLACE_ME');
}
