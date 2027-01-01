# Supabase Auth setup for OccasioNet

## Password recovery redirect

The Android app requests password recovery using this redirect:

`io.supabase.flutter://reset-callback/`

Add this exact URL to the Supabase project's allowed redirect URLs before testing password recovery on Android. The app's Android manifest registers the matching scheme and host. Web builds use the configured Supabase Site URL.

The recovery email must use the standard Supabase recovery confirmation link (for example, `{{ .ConfirmationURL }}`). When the app receives the recovery event, it opens the new-password screen and calls `updateUser(password: ...)`.

## Release security

- Enable Supabase Auth leaked-password protection before public release.
- Keep the publishable key in the Flutter client; never place a service-role key in the app.
- Test signup confirmation, resend confirmation, password recovery and sign-in on a real Android device and on the deployed web origin.
- This repository change does not modify hosted Auth settings. The redirect allowlist and leaked-password setting must be configured in the Supabase project.
