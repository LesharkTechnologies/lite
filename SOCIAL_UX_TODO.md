# ISPilo Social, Stories, Sharing, and Chat TODO

This backlog compares the current Flutter experience with common capabilities documented by TikTok, Instagram, Facebook, WhatsApp, and X. It is a functionality benchmark only. ISPilo must keep its own visual language, terminology, colors, interaction details, and information architecture.

## Research references

- TikTok: [sharing posts](https://support.tiktok.com/en/using-tiktok/exploring-videos/sharing), [direct messages](https://support.tiktok.com/en/using-tiktok/messaging-and-notifications/direct-message-settings), and [stories](https://support.tiktok.com/en/using-tiktok/creating-videos/tiktok-stories).
- Instagram: [share a post or reel to chat](https://help.instagram.com/1209246439090858), [story lifetime/archive](https://help.instagram.com/1729008150678239), and [share feed posts to stories](https://help.instagram.com/1013375002134043).
- Facebook: [share feed posts](https://www.facebook.com/help/messenger-app/163779957017799), [stories](https://www.facebook.com/help/285479642327541), and [stories versus reels](https://www.facebook.com/help/1026380301307372/).
- WhatsApp: [groups versus communities](https://faq.whatsapp.com/1088878800305460), [channels](https://faq.whatsapp.com/549900560675125), and [group status](https://faq.whatsapp.com/1310128517201866).
- X: [share a post](https://help.x.com/en/using-x/share-a-post), [direct messages](https://help.x.com/en/using-x/direct-messages), and [video sharing](https://help.x.com/en/using-x/x-videos).

## Existing ISPilo baseline

- [x] Social text, image carousel, PDF, and video posts.
- [x] Viewport-aware video autoplay, sound preference, buffering recovery, and look-ahead loading.
- [x] Likes, comments, replies, comment likes, save, report, hide, and block.
- [x] Public technician/ISP post previews and canonical profile routes.
- [x] Mall stories expire after 24 hours, auto-advance, preload media, resume viewed progress, and open linked products/shops.
- [x] Job chat supports text, images, short video, voice notes, typing state, read events, deletion, offline outbox behavior, and attachment previews.
- [x] Social chat supports message requests, text messages, typing state, realtime refresh, user reporting, and message reporting.
- [x] Live support chat uses `/support/chat`; no hardcoded support/admin phone number was found in Flutter.

## P0 — Sharing and navigation

- [ ] Add a consistent Share action to normal post cards, post detail, public-profile posts, and vertical video pages.
- [ ] Build an ISPilo recipient picker showing recent chats, search, selected recipients, and an optional message.
- [ ] Allow one post/video to be shared to one or multiple ISPilo chats without leaving the feed.
- [ ] Render shared posts in chat as structured preview cards containing post ID, author handle, text excerpt, thumbnail, media type, and canonical route—not copied raw media.
- [ ] Tapping a shared preview must open `/social/posts/:postId` and focus the original post/video.
- [ ] Add external share choices: copy link, device share sheet, WhatsApp, Telegram, X, and Instagram copy/open fallback.
- [ ] Preserve audience/privacy rules: a recipient who cannot access a post sees “This post is unavailable,” not leaked media.
- [ ] Add share count only after the API provides an authoritative count; do not fake counters locally.
- [ ] Add share/repost navigation to Mall stories: ISPilo chat, copy link, external share, linked product, and shop profile.
- [ ] Ensure every shared URL opens the exact profile, post, story, product, quotation, or Stack question on web and app deep links.

### Suggested data contract

- [ ] Add a generic chat attachment shape: `attachment_type`, `entity_id`, `canonical_path`, `preview_title`, `preview_text`, `preview_media_url`, `preview_media_kind`, and `author_handle`.
- [ ] Add repository methods for sending a shared entity to selected social conversations.
- [ ] Resolve previews from `entity_id` when opening chat so deleted/private content is handled correctly.

## P0 — Story metadata and controls

- [ ] Show relative publication time beside the shop/author, using the existing `MallStory.publishedAt` field (for example `12m`, `3h`, or `Yesterday`).
- [ ] Provide the exact date/time through semantics, tooltip, or an Info sheet.
- [ ] Show “expires in” only where useful; never replace the publication date with the media duration badge.
- [ ] Make the story avatar/name open the shop or author profile.
- [ ] Add reply and quick-reaction controls; route replies into the relevant shop/social conversation.
- [ ] Add story like/view counts and an owner-only viewer list when supported by the API.
- [ ] Add report, mute shop/author, and “not interested” actions.
- [ ] Add tap-left/tap-right navigation zones, swipe between authors, long-press pause, and visible paused state with accessibility labels.
- [ ] Decide whether ISPilo needs owner-only story archive/highlights. Do not build archive UI until retention and privacy rules are defined.

## P0 — Posts page redesign

- [ ] Replace the current utility-card feel with a dedicated feed hierarchy: compact author row, timestamp/audience, readable post body, edge-aligned media, and one stable action row.
- [ ] Keep Comment, Like, Share, and Save in consistent positions across text, image, and video posts.
- [ ] Put overflow actions—report, hide, block, delete, privacy—in the menu rather than mixing them with primary engagement.
- [ ] Show relative post time in feed and exact time in post detail/tooltip.
- [ ] Add a full-screen media viewer with author handle, caption, comments shortcut, share, and return-to-scroll-position behavior.
- [ ] Add image double-tap zoom and video scrub/progress controls without interfering with vertical scrolling.
- [ ] Add post skeletons that match final card dimensions to reduce layout jumps.
- [ ] Add accessibility semantics for media count, video state, mute state, action counts, and carousel position.
- [ ] Add empty, retry, offline, deleted-post, private-post, and blocked-author states.
- [ ] Consider repost/quote-post only after moderation, attribution, privacy, and notification rules are specified.

## P1 — Social chat parity

- [ ] Upgrade social chat from text-only to images, short videos, voice notes, documents, and structured shared-post previews.
- [ ] Add message replies with quoted context, forwarding, emoji reactions, edit window, copy, and delete-for-me/everyone policy.
- [ ] Add delivered/read states, timestamps grouped by day, unread divider, jump-to-latest, and reply navigation.
- [ ] Add conversation mute, pin, block, clear, media/files/links gallery, and search inside chat.
- [ ] Add multi-select forwarding to people or groups.
- [ ] Keep message-request limits and clearly show accepted, declined, blocked, and pending states.
- [ ] Use usernames in chat lists and headers when available; reserve full legal names for profile/account views.

## P1 — ISPilo Group and Channel links on Profile

- [ ] Add a “Community” section to the Profile page with two independently clickable holders:
  - ISPilo Group: `Icons.groups_rounded`
  - ISPilo Channel: `Icons.campaign_rounded`
- [ ] Load labels and URLs from server-managed app content/configuration. Never hardcode an invite URL or phone number in Flutter.
- [ ] Hide each holder when its URL is absent or disabled.
- [ ] Validate links through the existing URL allowlist and show a confirmation before leaving ISPilo.
- [ ] Show a copy-link secondary action and a clear external-link icon.
- [ ] Track link-open success/failure without storing private invite tokens in logs.

## P1 — Official support/admin identity

- [ ] Keep `/support/chat` as the primary in-app support route.
- [ ] If a support phone number must be displayed, fetch the active admin/support number from authenticated app configuration or the support-thread payload.
- [ ] Never hardcode an employee/admin phone number in Dart.
- [ ] Show an official ISPilo badge, support hours, response expectation, and escalation/report controls.
- [ ] Ensure admin reassignment updates the displayed support identity without requiring an app release.

## P2 — Discovery, creation, and governance

- [ ] Add hashtags, mentions, link previews, and tap-through search.
- [ ] Add post audience controls and reply/comment permissions in plain ISPilo terminology.
- [ ] Add drafts, failed-upload recovery, upload progress, video cover selection, trimming, captions, and alt text.
- [ ] Add creator analytics: views, watch time, completion rate, shares, profile visits, and job/profile conversion.
- [ ] Add groups only after defining membership, roles, invitations, moderation, visibility, and notification settings.
- [ ] Add channels only as one-way broadcasts with follow/unfollow, reactions/polls, muted-by-default notifications, admin roles, and public-link rules.
- [ ] Add story/post privacy tests, blocked-user tests, deleted-content tests, and deep-link authorization tests.

## Product-language cleanup

- [x] Remove “Jiji-style,” “WhatsApp-style,” and “Facebook-style” wording from Flutter UI and comments.
- [ ] Use ISPilo-native terms consistently: Posts, Videos, Stories, Chats, Community, Channel, Shop chat, and Support.
- [ ] Do not reference another product in visible labels, empty states, safety messages, source comments, or design documentation.

## Recommended implementation order

1. Story publication date and exact-time Info sheet.
2. Shared-entity model and canonical post/story routes.
3. Share button plus ISPilo recipient picker.
4. Shared post/video cards in social and job chats.
5. External share sheet and deep-link tests.
6. Posts page visual restructuring and full-screen media viewer.
7. Profile Community/Channel links from server configuration.
8. Social chat attachments, replies, reactions, forwarding, and read UI.
9. Story replies/reactions/viewers and moderation.
10. Groups/channels only after backend permission and moderation contracts are approved.

## Definition of done for sharing

- [ ] A user can share a text, image, carousel, or video post to one or more ISPilo chats in three taps or fewer after pressing Share.
- [ ] The chat receives a structured preview and optional message.
- [ ] The receiver can open the exact original content and return to the same chat position.
- [ ] External recipients receive a canonical HTTPS link with a useful preview.
- [ ] Private, removed, blocked, or expired content never leaks through cached previews.
- [ ] Share actions work on Android, iOS, and web and are covered by widget, repository, and route tests.
