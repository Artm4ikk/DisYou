# DiscYou — Data processing register (internal draft)
**As of:** 17 December 2026  
**Purpose:** internal inventory for completing the privacy notice and processor agreements. Not a public policy and not a complete audit.

## 1. Processing inventory

### Account and authentication
- Data: email, phone number, Supabase Auth user ID, authentication metadata, phone verification state, password authentication material managed by the auth provider.
- Purpose: registration, login, account security and account recovery.
- Systems: Supabase Auth; SMS delivery provider not identified.
- Open items: identify SMS provider and country; verify auth log retention; confirm account deletion procedure and legal basis per field.

### Profiles and social graph
- Data: username, display name, avatar URL, status text, profile timestamps, friend requests, friendships, community/channel memberships and invitations.
- Purpose: profile display, discovery, communication and access control.
- Systems: Supabase PostgreSQL and Storage. The avatar bucket `profile-avatars` is currently public; confirm whether public read is intentional and disclose public visibility clearly.
- Open items: confirm whether username/display name are public by default; define profile deletion and avatar cache invalidation. The avatar bucket is configured public, so URLs can be fetched outside the app; decide whether to make it private or explicitly disclose public visibility.

### Messages and user content
- Data: message text, conversation/channel identifiers, sender identifiers, timestamps, edit/reply metadata, reactions, attachment paths and metadata; images, voice recordings, video and files.
- Purpose: delivery, storage, display, moderation and user-requested cloud storage.
- Systems: Supabase PostgreSQL and Storage buckets `direct-chat-images`, `direct-chat-media`, `channel-media`, `community-emojis`, `user-cloud`.
- Open items: establish retention and deletion for each bucket; confirm private access policies; resolve audio MIME allow-list mismatch; define handling of content in a conversation after one participant deletes an account. No end-to-end encryption implementation was identified in the reviewed Flutter dependencies/source; do not claim message or call E2EE.

### Presence and typing
- Data: user ID, last-seen timestamp, conversation/channel IDs, last-typed timestamp.
- Purpose: online/offline and typing indicators.
- Systems: Supabase PostgreSQL / Realtime.
- Open items: define retention/expiry and whether these signals are visible to all friends, community members or only specific contacts.

### Calls
- Data: caller/callee IDs, call type, room ID, status and timestamps; real-time media stream and connection metadata.
- Purpose: establish and operate audio/video calls.
- Systems: Supabase call metadata; LiveKit for real-time media and tokens.
- Open items: LiveKit legal entity, region, subprocessors, media recording/transcription settings, diagnostic logs and retention. Do not state that calls are never recorded until verified in provider configuration.

### Push notifications
- Data: FCM device token, platform, sender display name, message excerpt (up to 180 characters) or attachment description, call notification data.
- Purpose: deliver push notifications.
- Systems: Supabase Edge Function and Google Firebase Cloud Messaging.
- Open items: Google/Firebase legal entity and processing locations; project data-processing terms; retention and deletion of FCM tokens; consider whether message previews should be disabled or configurable for privacy.

### Diagnostics and support
- Data: application/device/network diagnostics and service logs where collected; user-submitted support/complaint text and contact data.
- Systems: Supabase logs and the actual support mailbox provider [identify].
- Open items: enumerate log fields, IP collection, retention and access; name mailbox provider; create complaint log and retention schedule.

## 2. Hosting and transfer risk
Current Supabase project region: `eu-west-1` (EU West / Ireland). This fact is verified from the project metadata. The legal consequences depend on the data subjects, collection flow, exact database use and statutory exceptions; Russian counsel must assess. Do not represent the current setup as compliant with Russian localization. Confirm all secondary providers' regions separately.

## 3. Required retention schedule
No verified schedule is currently available. Owner must approve actual periods and ensure the technical system enforces them:
- Auth/account records: [period/event].
- Profiles/social graph: [period/event].
- Messages and attachments: [period/event].
- Voice/video media and call metadata: [period/event].
- Push tokens: [period/event].
- Security and application logs: [period/event].
- Support/complaint records: [period/event].
- Backups and processor copies: [rotation/final deletion].

## 4. Required processor register
For each provider, record: legal entity, registered address, service, role (processor/subprocessor/independent controller), country, data categories, purpose, transfer basis/notification, DPA date, subprocessors, retention, deletion SLA, incident notice SLA and contact.
