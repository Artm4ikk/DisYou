# DiscYou

**Your community. Your vibe.**

DiscYou is a Flutter community and messaging app built with Supabase.

## Current implementation

- Neon-purple Android interface and app navigation.
- Email/password registration and sign-in.
- Phone number linking with SMS verification (requires a configured Supabase SMS provider).
- User profiles with editable display name, username, avatar and status text, plus a shareable DiscYou ID QR card and QR friend scanner.
- Private personal cloud storage for documents, images and videos (up to 100 MB per file).
- Per-user direct-chat wallpapers with five built-in color themes.
- Communities, membership, text channels and realtime channel messages.
- Friend requests, friendships and one-to-one direct conversations.
- Realtime direct messages, private image sharing, video playback, document attachments and recorded voice messages (50 MB media limit).
- Friend-only online/offline presence and realtime typing indicators in direct chats and community channels.
- Private community channels with per-channel member access lists; owners and moderators retain access.
- Custom community emoji uploaded by owners and moderators, available in channel reactions.
- Automatic anti-spam limits for message bursts and repeated duplicate messages in direct chats and channels.
- Channel and direct-chat message replies, editing, deletion and emoji reactions.
- One-to-one audio/video calls and group audio/video rooms in community channels using LiveKit, with microphone and camera controls (requires configured LiveKit secrets and real-device testing).
- Push-notification integration (requires Firebase and the Supabase push-notification function).

Features are under active development. A successful CI build does not prove that every flow works against production services or on every Android device.

## Technology

- Flutter / Dart
- Supabase Auth, Postgres, Row Level Security, Realtime and Storage
- LiveKit for audio rooms/calls
- Firebase Cloud Messaging for Android push notifications

## Supabase setup

Run the SQL files in this order in Supabase Dashboard -> SQL Editor:

1. `supabase/schema.sql`
2. `supabase/community_schema.sql`
3. `supabase/direct_messages_schema.sql`
4. `supabase/member_management.sql`
5. `supabase/community_invites.sql`
6. `supabase/profile_avatars.sql`
7. `supabase/messaging_features.sql`
8. `supabase/direct_chat_media.sql`
9. `supabase/presence_and_typing.sql`
10. `supabase/private_channels.sql`
11. `supabase/community_emojis.sql`
12. `supabase/channel_typing.sql`
13. `supabase/video_calls.sql`
14. `supabase/user_cloud.sql`
15. `supabase/anti_spam.sql`
16. `supabase/chat_wallpapers.sql`

Some later-stage integrations also require Edge Functions and provider configuration. Do not run the scripts against a production database without reviewing the target project first.

## Local Android development

```bash
flutter create --platforms=android .
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

Use only the public anon/publishable key in the client. Never embed a database password or `service_role` key in the app or commit them to Git.

Email confirmation may be enabled in Supabase Auth. Phone registration requires Phone Auth and an SMS provider to be configured. Phone numbers must use international format, for example `+4915112345678`.

## Current limitations and next work

- Voice recording and playback are implemented in direct chats; device testing is still required.
- Community voice rooms support optional video; one-to-one and group calls still need real-device testing.
- Community-channel media attachments are still future work.
- Friend presence and typing indicators in direct chats and channels are implemented; multi-device and real-network behavior still needs end-to-end testing.
- Secret chats, AI-assisted moderation and DiscYou Plus remain planned.
- One-to-one audio/video calls need real-device testing with the deployed LiveKit token function.
- Full account, messaging, permissions, storage and notification flows require end-to-end tests with multiple real accounts.

The project is an active alpha, not a production-ready public release.
