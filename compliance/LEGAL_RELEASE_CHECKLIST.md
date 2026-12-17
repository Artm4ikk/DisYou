# DiscYou — Legal release checklist (internal)
**Version:** draft 2.0 — 17 December 2026  
**Not a user-facing document. Do not include in Flutter assets.**

## Release blockers (must all be closed)
- [ ] Replace all bracketed fields in the five user-facing legal documents with verified operator details and working contact channels.
- [ ] Obtain Russian legal review of operator status, terms, consumer-law implications, minors, content moderation and personal-data processing.
- [ ] Resolve Russian data-localization risk. Current Supabase project region is EU West (Ireland); determine whether a Russian database/storage deployment is required and migrate primary collection/recording/storage/updates/retrieval before serving Russian citizens, unless counsel documents a specific statutory exception.
- [ ] Map every provider legal entity, country, subprocessor, data category, purpose, retention, transfer mechanism and DPA/processing instruction.
- [ ] Identify the SMS provider used by Supabase Auth and confirm where phone numbers and OTP metadata are processed.
- [ ] Identify LiveKit contracting entity and media region; confirm whether media is recorded, transcribed, logged or retained.
- [ ] Review Firebase/Google terms, project settings, FCM payload processing and international transfer implications.
- [ ] File the operator notification to Roskomnadzor before processing where required; separately assess and, where required, notify cross-border transfers before they begin.
- [ ] Define a real retention schedule for account data, messages, attachments, logs, complaints, push tokens and backups.
- [ ] Implement account deletion across Auth, PostgreSQL, all Storage buckets, FCM tokens, LiveKit-related data and processors; test end-to-end.
- [ ] Implement a report/complaint path, triage and appeal process; establish urgent child-safety escalation.
- [ ] Implement consent records only for purposes that legally rely on consent. Save exact text/version, purpose, timestamp, action and withdrawal.
- [ ] Decide age policy. 12+ store rating is not a legal consent mechanism. Implement age and guardian-representation requirements before permitting minors.
- [ ] Confirm whether the operator's activity requires business registration / tax / consumer disclosures before monetization or public commercial operation.
- [ ] Remove all project placeholders and draft banners only after the above checks are complete.
- [ ] Have counsel approve the final publication build and the exact in-app consent/notice flows.

## Confirmed technical observations
- Supabase project currently reports region `eu-west-1` (EU West / Ireland).
- Supabase project contains Auth, PostgreSQL, Storage, Realtime and Edge Functions.
- Current Edge Functions: `push-notification` and `livekit-token`.
- Current push function calls Google OAuth and Firebase Cloud Messaging. For direct messages it constructs a notification containing sender display name and up to 180 characters of message text; attachment notifications use descriptive text. Device FCM tokens are stored in `public.push_tokens`.
- App code uses email/password registration and login, and links/verifies a phone number by SMS OTP. The configured SMS provider was not identified in source review.
- LiveKit is used for audio/video. Its tenant region and media-retention/recording settings were not established from the app source.
- Database tables include profiles, direct messages/conversations, communities/channels/messages, friendships/friend requests, reactions, presence/typing, call metadata, push tokens and cloud-file metadata.
- Storage buckets found: `profile-avatars` is public; `channel-media`, `community-emojis`, `direct-chat-images`, `direct-chat-media` and `user-cloud` are private.
- Current code did not show a complete account-deletion workflow or durable consent-version ledger.
- Current Flutter dependency list includes Supabase Flutter, LiveKit, Firebase Core/Messaging, record, audioplayers and image_picker. No analytics SDK was evident in this dependency list; perform a complete build/SDK scan before making a public statement.
- The current `direct-chat-images` bucket allow-list shown by Storage metadata did not include `audio/mp4`, while the voice-message code uploads audio/mp4 to that bucket. This is a technical configuration item to resolve separately; do not describe voice upload as verified until tested.

## Statutory reference points for counsel
- Federal Law No. 152-FZ: Articles 5–6 (principles and grounds), 9 (consent), 12 (cross-border transfers), 18(5) (localization), 18.1 and 19 (organizational/security measures), 21 (blocking, cessation and destruction), 22 (operator notification).
- Civil Code of the Russian Federation: Articles 26 and 28 (minors' capacity); Article 23 (entrepreneurial activity by citizens).
- Consumer protection requirements and the legal status of the operator must be reviewed before paid/commercial features are enabled.

## Publication rule
This package is a carefully prepared draft, not a legal opinion and not a certification of compliance. Do not merge it into the production branch or publish it in the app until the release blockers are closed and counsel approves the final facts and wording.
