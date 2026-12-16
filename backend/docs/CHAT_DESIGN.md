# Chat: direct messages and read channels (design proposal)

| | |
|---|---|
| **Status** | Draft, waiting for a decision |
| **Date** | 2026-12-10 |
| **Scope** | Backend (Rails), web, iOS and Android (Hotwire Native) |
| **Asked for** | Use Campfire to add (1) one-to-one messages started from a profile, and (2) a channel for each new club read |

---

## TL;DR

**I recommend not integrating Campfire.** Build a small chat module inside LitLoop instead, using Campfire's proven patterns (it is MIT-licensed, so code can be copied with attribution).

Campfire is a well-built **standalone, single-community chat app**. LitLoop needs chat **inside** an app that already has users, clubs, private visibility rules, reads, four languages and native shells. Almost every part of Campfire that would touch LitLoop would need changing: identity, membership, visibility, language, notifications and look. At that point we would be maintaining a fork of a fast-moving codebase (it tracks Rails `main` and gets commits every day) plus a sync layer between two databases. The parts of Campfire that are actually useful here are a few hundred lines of model logic, and we can borrow those directly.

The recommended path, in order of value:

1. **Read channels first.** One chat room per `BookRead`, for the club members taking part. This matches the product principle that *"the scheduled read is the unit of value."*
2. **Direct messages second.** Start a DM from someone's profile, limited at first to people who **share a club**.
3. **Native push notifications third.** This is the part Campfire would not have solved either.

Everything runs on what LitLoop already has (Rails 8, Solid Cable, Solid Queue, Turbo Streams, SQLite). There is **no new service, container, database or domain.**

```mermaid
flowchart LR
    subgraph Today["What you asked for"]
        CF["Campfire as the chat engine"]
    end
    subgraph Rec["What I recommend"]
        NC["Native chat module in LitLoop<br/>(Campfire patterns, LitLoop stack)"]
    end
    Today -- "identity, visibility, i18n,<br/>mobile, push all mismatch" --> Rec
```

---

## 1. Goals and non-goals

### Goals

- **DMs:** a "Message" button on `/users/:id` opens a private one-to-one conversation.
- **Read channels:** when a club schedules a read, it gets a chat room scoped to that read, for talking about that book and the meetup.
- Real-time delivery on web, iOS and Android, with unread indicators.
- The same rules as everywhere else in LitLoop: private clubs stay private, and the UI is translated into all four locales (en, am, zh-CN, zh-TW).
- Safety features that app stores require for user-generated content: block, report, remove.

### Non-goals (for v1)

- Group DMs, threads, reactions, file and image uploads, voice notes, message search, bots and webhooks.
- A general "club lounge" room that isn't tied to a read. This is easy to add later because the model allows it.
- Web Push in the browser (see [§5.7](#57-notifications)).
- End-to-end encryption.

---

## 2. What Campfire is today (checked on 2026-12-10)

Source: [`basecamp/once-campfire`](https://github.com/basecamp/once-campfire), MIT license, active (commits on 2026-12-08 and 2026-12-09).

| Aspect | Campfire | LitLoop | Fit |
|---|---|---|---|
| Shape | Standalone app, Docker image, one "Account" per install | Product with its own domain model | ❌ |
| Rails | `rails` from **GitHub `main`** (edge) | `~> 8.0.3` | ❌ |
| Users and auth | Own `users` table, `has_secure_password`, own `sessions`, invite **join codes**, bot keys. No SSO/OIDC. | Devise and email, Telegram (OIDC and Mini App), LINE, Google | ❌ |
| Membership model | New users **automatically join every Open room** (`after_create_commit :grant_membership_to_open_rooms`). The user directory is account-wide. | Clubs, private clubs, owner/admin/member roles | ❌ |
| Rooms | `Rooms::Open`, `Rooms::Closed`, `Rooms::Direct` (STI) | Needs rooms tied to a `BookRead` | ⚠️ concept fits |
| Jobs | **Resque** and `resque-pool` on Redis | Solid Queue | ❌ |
| Realtime | Action Cable on **Redis**, custom channels (presence, typing, unread) | Solid Cable (SQLite), not used yet | ⚠️ |
| Rich text | Lexxy / Action Text | Plain text and `rails_autolink` | ⚠️ |
| Notifications | **Web Push (VAPID) only** | Email (Resend). Telegram bot token exists. No push yet. | ❌ (see §5.7) |
| Languages | `en.yml` only | en, am, zh-CN, zh-TW | ❌ |
| Design | Its own CSS | Tailwind/DaisyUI with `theme.toml` tokens shared with the native apps | ❌ |
| API | Bot API: post, edit, delete messages with a bot key. **No API to create users or rooms.** | Would need to create users and rooms from LitLoop | ❌ |

---

## 3. Options considered

### Option A: Run Campfire next to LitLoop (sidecar)

```mermaid
flowchart TB
    subgraph Clients
        Web["Browser"]
        iOS["iOS app (Hotwire Native)"]
        And["Android app (Hotwire Native)"]
    end

    subgraph Server["Kamal host"]
        Proxy["kamal-proxy"]
        subgraph LL["litloop.club container"]
            LLApp["LitLoop Rails 8.0<br/>Devise, Solid Queue"]
            LLDB[("production.sqlite3")]
        end
        subgraph CFc["chat.litloop.club container (FORK)"]
            CFApp["Campfire Rails edge<br/>+ SSO bridge (new)<br/>+ provisioning API (new)<br/>+ i18n (new)<br/>+ theme (new)"]
            CFDB[("campfire.sqlite3")]
            Resque["Resque workers"]
        end
        Redis[("Redis<br/>(shared accessory)")]
    end

    Web & iOS & And --> Proxy
    Proxy --> LLApp
    Proxy --> CFApp
    LLApp --> LLDB
    CFApp --> CFDB
    CFApp --> Redis
    Resque --> Redis
    LLApp -- "provision users/rooms,<br/>sync memberships, bans, deletes" --> CFApp
    LLApp -.->|"signed JWT handoff (SSO)"| CFApp
    CFApp -.->|"webhooks: new message<br/>(for push/email)"| LLApp
```

Changes this would need **inside the Campfire fork**:

1. An SSO endpoint that accepts a short-lived JWT signed by LitLoop and signs the user in (LitLoop already has the `jwt` gem). It must replace or bypass the join-code and password flow.
2. An admin provisioning API: upsert users, create `Rooms::Closed` per read, grant and revoke memberships, ban, and delete users.
3. Remove the auto-join to Open rooms and the account-wide user directory and autocomplete, so members of private clubs are not exposed.
4. Rules for who may DM whom, such as shared-club checks. Campfire has no knowledge of clubs, so LitLoop would have to push these rules in.
5. Translations into am, zh-CN and zh-TW for every view, mailer and JS string.
6. Restyle to the vellum/spruce design system.
7. Native push (APNs/FCM), or webhooks back to LitLoop so LitLoop can send it.
8. Rebase all of the above onto upstream regularly, which tracks edge Rails.

Changes needed **in LitLoop**: a sync service with retry and reconciliation jobs, an SSO launcher, path configuration so the apps open `chat.litloop.club` in the web view, deep links for a second domain, an account-deletion hook, and a second app to deploy, monitor, back up and keep secrets for (`SECRET_KEY_BASE`, VAPID keys, SMTP).

### Option B: Copy Campfire's code into LitLoop (vendor it)

Copy the models, controllers, channels and views into `backend/`. This removes the second service but brings the stack conflicts inside: Campfire's `User` collides with LitLoop's Devise `User`, its jobs assume Resque, its channels assume Redis, it needs edge Rails and Lexxy, and its views assume its own CSS. After untangling all of that there is no upstream left to pull from. We would have built Option C, just starting from a much larger and less suitable base.

### Option C (recommended): a native chat module that borrows Campfire's patterns

Build about 3 tables, 3 models, 4 controllers and 1 channel inside LitLoop, on Solid Cable and Solid Queue. Borrow the Campfire ideas that work well (details in the [Appendix](#appendix-campfire-patterns-to-borrow)).

### Option D: Link to Telegram or LINE groups

Add a "Chat group link" field to a read and let organizers paste a Telegram group invite. This needs almost no engineering, and many members already use Telegram. But the conversation leaves LitLoop, which goes against the product purpose ("*without stitching together chat threads...*"). Bots also cannot create groups, so this is always manual. It is a reasonable **stopgap** while Option C is built.

### Comparison

| | A: Sidecar | B: Vendor | **C: Native** | D: Link-out |
|---|---|---|---|---|
| Time to first useful release | Long | Long | **Medium** | Very short |
| New infrastructure | 2nd app, Resque, shared Redis, subdomain, TLS | Redis for cable/jobs | **None** | None |
| Single sign-in in the apps | Needs SSO bridge | ✅ | ✅ | ❌ |
| Private-club rules enforced once | ❌ duplicated in sync | ✅ | ✅ | ❌ |
| 4 languages | Must translate fork | Must translate | ✅ existing i18n | n/a |
| Matches design system | Restyle fork | Restyle | ✅ | n/a |
| Native push | Still to build | Still to build | Still to build | ✅ (Telegram's) |
| Ongoing maintenance | **High** (fork rebases, sync drift) | Medium | **Low** | None |
| Upstream benefit kept | Partially | None | None (patterns only) | n/a |

---

## 4. Why I recommend against Campfire

1. **Two user systems.** Every LitLoop user would also exist as a Campfire user. Sign-in, name and photo changes, deletions, bans and Telegram/LINE accounts with placeholder emails all have to stay in sync across two databases with no shared transaction. Each sync bug becomes a privacy bug, for example someone removed from a private club who can still read its channel.
2. **Opposite trust models.** Campfire assumes one trusted community where everyone can see everyone and new people join every open room. LitLoop has private clubs and strangers. Removing Campfire's assumptions is the bulk of the fork.
3. **It doesn't solve the hard part.** The hardest part of mobile chat is **notifications**. Campfire uses Web Push, which does not work inside the iOS Hotwire Native web view. APNs/FCM has to be built either way.
4. **Two domains in the native apps.** Different cookies, a second sign-in, a second set of deep links and path rules, and a UI that doesn't match the rest of the app.
5. **Stack drift.** Edge Rails, Resque and Redis-backed cable versus LitLoop's Rails 8.0 and the Solid trio. The upstream gets commits most days, so the fork would always be behind or always being rebased.
6. **The useful part is small.** The core ideas (rooms, memberships with `unread_at` and involvement, finding a DM room by its exact members, broadcasting messages with Turbo Streams, idempotent `client_message_id`) are a few hundred lines. Copying them is cheaper than carrying the other 95% of Campfire.

**When Campfire *would* be the right choice:** if you wanted a separate community chat server (for example one LitLoop-wide hangout or an organizers' lounge) with its own sign-up, not linked to clubs or reads. Then running stock Campfire on `chat.litloop.club` with **no fork** and linking to it is fine and cheap. That is a different feature from the one requested.

---

## 5. Recommended design

### 5.1 Architecture overview

```mermaid
flowchart TB
    subgraph Clients
        Web["Browser<br/>Turbo + Stimulus"]
        Apps["iOS / Android<br/>Hotwire Native web view<br/>+ bridge components"]
    end

    subgraph Rails["LitLoop Rails app (single container, Puma + Thruster)"]
        direction TB
        subgraph HTTP["Controllers"]
            Inbox["Chat::InboxController<br/>/messages"]
            Directs["Chat::DirectsController<br/>POST /users/:id/message"]
            Rooms["Chat::RoomsController<br/>/chat/rooms/:id"]
            Msgs["Chat::MessagesController<br/>create / update / destroy"]
            Reports["Chat::ReportsController"]
            Blocks["BlocksController"]
        end
        subgraph Cable["Action Cable"]
            Conn["ApplicationCable::Connection<br/>(Devise/Warden user)"]
            RoomCh["Chat::RoomChannel<br/>(authorizes on subscribe)"]
            UserCh["Chat::UnreadChannel<br/>(per-user badge stream)"]
        end
        subgraph Domain["Models"]
            Room["Chat::Room<br/>(Direct | Read)"]
            Mem["Chat::Membership"]
            Msg["Chat::Message"]
            Block["UserBlock"]
            Rep["Chat::Report"]
        end
        subgraph Jobs["Solid Queue jobs"]
            Notify["Chat::NotifyJob<br/>(debounced)"]
            Purge["Chat::DestroyRoomJob"]
        end
    end

    subgraph Storage["storage/ volume"]
        Primary[("production.sqlite3<br/>chat_* tables")]
        CableDB[("cable.sqlite3<br/>Solid Cable")]
        QueueDB[("queue.sqlite3<br/>Solid Queue")]
    end

    subgraph Out["Outbound notifications"]
        APNs["APNs"]
        FCM["FCM"]
        TG["Telegram Bot API"]
        Mail["Resend (email)"]
    end

    Web & Apps -- "HTTPS (Turbo)" --> HTTP
    Web & Apps -- "WebSocket /cable" --> Conn
    Conn --> RoomCh & UserCh
    HTTP --> Domain
    Domain --> Primary
    Msg -- "broadcast_*_to (Turbo Streams)" --> CableDB
    CableDB --> RoomCh & UserCh
    Msg -- "after_create_commit" --> Notify
    Notify --> QueueDB
    Notify --> APNs & FCM & TG & Mail
```

Key properties:

- **One app, one sign-in, one set of rules.** Room access is checked with the same `BookClub#private_info_visible_to?` logic the rest of the app uses.
- **Solid Cable is already configured** (`config/cable.yml`, separate `cable` SQLite database, 0.1s polling). It is just unused today. No Redis is needed for chat. The existing Redis accessory stays only for Stoplight.
- **Chat writes don't block cable writes.** Broadcasts go to the separate cable database file, so they don't compete for the primary database's write lock.

### 5.2 Data model

```mermaid
erDiagram
    users ||--o{ chat_memberships : "has"
    users ||--o{ chat_messages : "writes (creator)"
    users ||--o{ user_blocks : "blocks (blocker)"
    users ||--o{ user_blocks : "is blocked (blocked)"
    users ||--o{ chat_reports : "files (reporter)"
    book_reads ||--o| chat_rooms : "has channel"
    chat_rooms ||--o{ chat_memberships : "has"
    chat_rooms ||--o{ chat_messages : "contains"
    chat_messages ||--o{ chat_reports : "reported in"
    users ||--o{ action_push_native_devices : "registers (phase 3)"

    chat_rooms {
        integer id PK
        string type "Chat::Rooms::Direct | Chat::Rooms::Read"
        integer book_read_id FK "unique, null for directs"
        string direct_key "unique, sorted user ids e.g. 12:57"
        datetime last_message_at
        datetime created_at
    }
    chat_memberships {
        integer id PK
        integer room_id FK
        integer user_id FK
        string involvement "everything | mentions | nothing"
        datetime unread_at "null = read"
        datetime last_notified_at
        datetime created_at
    }
    chat_messages {
        integer id PK
        integer room_id FK
        integer creator_id FK "nullify on account delete"
        text body
        string kind "user | system"
        string client_message_id "unique per room"
        datetime edited_at
        datetime deleted_at "soft delete, body cleared"
        datetime created_at
    }
    user_blocks {
        integer id PK
        integer blocker_id FK
        integer blocked_id FK "unique (blocker, blocked)"
    }
    chat_reports {
        integer id PK
        integer message_id FK
        integer reporter_id FK
        string reason
        string status "open | actioned | dismissed"
        integer reviewed_by_id FK
    }
```

Notes:

- **`direct_key`** (sorted participant ids) with a **unique index** guarantees one DM room per pair. This is simpler than Campfire's `GROUP BY ... HAVING` lookup and is enforced by the database. Two people opening the same conversation at the same moment both end up in the same room (`create_or_find_by`).
- **`book_read_id` unique** means one channel per read.
- **Plain-text body** in v1, rendered with `rails_autolink` (already in the Gemfile) and `simple_format`. Action Text/Lexxy can be added later if needed.
- **Indexes:** `chat_messages (room_id, created_at)`, `chat_memberships (user_id, unread_at)`, `chat_memberships (room_id, user_id) UNIQUE`, `chat_messages (room_id, client_message_id) UNIQUE`.

### 5.3 Direct messages

#### Who can message whom

```mermaid
flowchart TD
    A["Viewer opens /users/:id"] --> B{"Viewer == profile owner?"}
    B -- yes --> X["No Message button"]
    B -- no --> C{"Either has blocked the other?"}
    C -- yes --> X
    C -- no --> D{"DM room already exists<br/>between them?"}
    D -- yes --> OK["Show Message button"]
    D -- no --> E{"Share at least one club?<br/>(@shared_clubs is already computed<br/>by the users controller)"}
    E -- yes --> OK
    E -- no --> F{"Policy setting"}
    F -- "shared-club only (recommended v1)" --> X
    F -- "anyone signed in" --> OK
```

Requiring a shared club in v1 sharply limits spam and harassment: a stranger cannot cold-message someone. Organizers can still be reached through their club. **This is your decision** (see §8).

#### Starting a conversation

```mermaid
sequenceDiagram
    autonumber
    actor A as Abebe (viewer)
    participant P as Profile page
    participant DC as Chat::DirectsController
    participant R as Chat::Rooms::Direct
    participant DB as SQLite (primary)

    A->>P: Tap "Message" on Selam's profile
    P->>DC: POST /users/:selam_id/message
    DC->>DC: Chat::DirectPolicy.allowed?(abebe, selam)
    alt not allowed
        DC-->>A: 403 / flash "You can't message this reader"
    else allowed
        DC->>R: find_or_create_for(abebe, selam)
        R->>DB: create_or_find_by(direct_key: "12:57")
        DB-->>R: room (new or existing)
        R->>DB: upsert memberships (involvement: everything)
        DC-->>A: 303 redirect to /chat/rooms/:id
    end
```

A POST, not a GET link, so Turbo prefetch and crawlers can't create rooms.

### 5.4 Read channels

#### Lifecycle

The state is **calculated from `meetup_time`** rather than stored, so no cron job is needed to "close" channels:

```mermaid
stateDiagram-v2
    [*] --> Open: BookRead created<br/>(after_create_commit creates the room)
    Open --> Open: meetup rescheduled
    Open --> ReadOnly: now > meetup_time + 14 days<br/>(configurable, calculated)
    ReadOnly --> Open: meetup moved into the future
    Open --> Destroyed: BookRead destroyed
    ReadOnly --> Destroyed: BookRead destroyed
    Destroyed --> [*]: destroy-room job<br/>deletes messages in batches
```

- The channel title follows `BookRead#display_title`, so a poll read is renamed when the book is chosen. The chat posts a system message such as *"The club picked **Fikir Eske Mekabir**"* on `select_book`.
- System messages are also posted when the meetup time or place changes, alongside the existing `queue_schedule_update_invite`.
- **Swap reads** have no single book. My default is that they still get a channel for logistics (§8 decision).

#### Who is in the channel

```mermaid
flowchart LR
    subgraph Club["Club members (can SEE the read)"]
        direction TB
        H["Host"] --> M
        Adm["Club admins / owner"] --> M
        RS["RSVP going / waitlisted"] --> M
        Post["Anyone who posts"] --> M
        Join["Anyone who taps Join"] --> M
        M["Chat::Membership<br/>(gets unread + notifications)"]
        Other["Other club members"] -.->|"can read, tap Join to follow"| M
    end
    NonMember["Non-members"] -- "public club: can read only<br/>private club: no access" --> Club
```

| Event | Effect on membership |
|---|---|
| Read created | Host and club admins get memberships (`everything`) |
| RSVP `going` / `waitlisted` | Membership created (`everything`) |
| RSVP `cancelled` | Involvement lowered to `mentions` (they keep history) |
| Member posts in the channel | Membership created if missing |
| User leaves or is removed from the club | Membership revoked and their live cable connections reset |
| Club made private | Non-members lose access on the next request or subscription check |

**Posting** requires being a club member. **Reading** follows `book_club.private_info_visible_to?(user)`. Memberships are created only for people who are actually involved, so a 300-member public club doesn't write 300 rows per message.

Where it appears: a "Chat" section in the read's existing `book_reads/_section_nav`, plus a link on the club page next to each upcoming read.

### 5.5 Real-time delivery

```mermaid
sequenceDiagram
    autonumber
    actor S as Sender (web or app)
    participant MC as Chat::MessagesController
    participant M as Chat::Message
    participant DB as primary.sqlite3
    participant SC as Solid Cable (cable.sqlite3)
    participant RC as Chat::RoomChannel
    actor R as Other members (connected)
    participant Q as Solid Queue

    S->>S: Stimulus composer renders a pending bubble<br/>(client_message_id = uuid)
    S->>MC: POST /chat/rooms/:id/messages (Turbo Stream)
    MC->>MC: authorize: member? not read-only? not blocked?<br/>rate_limit (Rails 8 built-in)
    MC->>M: create!(body, client_message_id)
    M->>DB: INSERT message, UPDATE room.last_message_at,<br/>UPDATE memberships SET unread_at (only where NULL)
    M-->>SC: after_create_commit broadcast_append_to room
    M-->>SC: broadcast badge refresh to each unread member's user stream
    M-->>Q: Chat::NotifyJob.set(wait: 2.minutes)
    MC-->>S: turbo_stream replace pending bubble (dedupe by client_message_id)
    SC-->>RC: poll (100ms) picks up broadcast
    RC-->>R: <turbo-stream action="append">
    R->>R: Stimulus: stick to bottom, mark read if visible
    R->>MC: (debounced) PATCH /chat/rooms/:id/read
```

**Authorization on the socket.** Turbo's default `turbo_stream_from` only checks that the stream name is signed. Signed names never expire, so someone removed from a private club could keep listening on an open tab. Instead:

```ruby
# app/channels/chat/room_channel.rb
class Chat::RoomChannel < Turbo::StreamsChannel
  def subscribed
    room = Chat::Room.find_by(id: params[:room_id])
    return reject unless room&.readable_by?(current_user)
    super
  end
end
```

```erb
<%= turbo_stream_from @room, channel: Chat::RoomChannel, data: { room_id: @room.id } %>
```

When a membership is revoked, call `ActionCable.server.remote_connections.where(current_user: user).disconnect`. The client reconnects, and its re-subscription is rejected. This is the same approach as Campfire's `reset_remote_connections`.

**Connection identity** (new file; LitLoop has no `app/channels` yet):

```ruby
# app/channels/application_cable/connection.rb
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user
    def connect
      self.current_user = env["warden"].user || reject_unauthorized_connection
    end
  end
end
```

The Devise session cookie is sent with the WebSocket upgrade on the same origin, in the browser and in the native web views.

### 5.6 Unread state and the inbox

- `/messages` (the inbox) lists the user's memberships, ordered by `rooms.last_message_at`, with unread ones in bold. DMs and read channels appear in one list with a type icon (or two tabs, to be decided at the design stage).
- **Badge:** count of `memberships.where.not(unread_at: nil)`, sent over a per-user stream (`Chat::UnreadChannel`) so the header and the app tab update live.
- **Mark read:** when the room is open and the newest message is visible, a debounced `PATCH /chat/rooms/:id/read`.

### 5.7 Notifications

The goal is to notify people who aren't looking without spamming those who are. A **debounced job** avoids tracking presence: it runs 2 minutes after a message and does nothing if the recipient has read it by then.

```mermaid
flowchart TD
    A["Chat::Message created"] --> B["Chat::NotifyJob (wait 2 min)"]
    B --> C{"For each membership<br/>except sender"}
    C --> D{"Still unread?<br/>(unread_at <= message.created_at)"}
    D -- no --> Z["skip"]
    D -- yes --> E{"involvement"}
    E -- nothing --> Z
    E -- mentions --> F{"Mentioned?"}
    F -- no --> Z
    F -- yes --> G
    E -- everything --> G{"Notified for this room<br/>in last 10 min?<br/>(last_notified_at)"}
    G -- yes --> Z
    G -- no --> H{"Channels available"}
    H -- "has app device (phase 3)" --> P["APNs / FCM push<br/>(action_push_native)"]
    H -- "telegram_id + bot consent" --> T["Telegram bot DM"]
    H -- "real_email?" --> M["Email digest<br/>(Resend, hourly batch)"]
    P & T & M --> U["update last_notified_at"]
```

| Channel | Phase | Notes |
|---|---|---|
| In-app badge and inbox | 1 | No setup needed |
| Email digest | 2 | Resend is already set up. Skip `@telegram.com` / `@line.com` placeholder addresses (`User#real_email?`). Include an unsubscribe link and a per-user setting. |
| Telegram bot message | 2 (optional) | Many members sign in with Telegram. A bot can only message a user who has started it or allowed `request_access: "write"` on Telegram Login, so consent must be captured. |
| **Native push (APNs/FCM)** | 3 | [`action_push_native`](https://github.com/rails/action_push_native) (Rails, supports both). Needs an app release with a registration bridge component. **Most of your manual setup is here.** |
| Web Push (desktop browsers) | Not planned | Not available in the iOS web view, and of little value compared with the effort |

### 5.8 Mobile apps (Hotwire Native)

Most of the chat UI is server-rendered and appears in the apps automatically. Native work:

```mermaid
flowchart LR
    subgraph Server["Rails (no app release needed)"]
        PC["ConfigurationsController<br/>ios_v1 / android_v1 path rules:<br/>/chat/rooms/* pull_to_refresh off"]
        TB["bridge--tab-bar: hide-when-pushed<br/>on room pages (composer at bottom)"]
        Badge["bridge--tab-bar: new 'badge' event"]
        Reg["bridge--push: send token to<br/>POST /push_devices"]
    end
    subgraph Native["Native (app release needed)"]
        Tab["5th tab: Messages<br/>(Tabs.swift / Tabs.kt)"]
        TBC["TabBarComponent: handle 'badge'"]
        PushC["PushComponent (new): request permission,<br/>get APNs/FCM token, open room on tap"]
        Ent["iOS: Push capability, AppDelegate<br/>Android: Firebase, POST_NOTIFICATIONS"]
    end
    Badge --> TBC
    Reg --> PushC
    PC -.->|"fetched at launch"| Native
```

| Item | Phase | Release needed? |
|---|---|---|
| Room pages and composer in the web view | 1 | No |
| Path rule: disable pull-to-refresh on `/chat/rooms/` (it conflicts with scrolling up for history) | 1 | No (served by `ConfigurationsController`) |
| Composer stays above the keyboard and doesn't sit under the tab bar (see recent fix `15407be`) | 1 | Possibly. Test on both platforms first. |
| "Messages" as a 5th tab with an unread badge | 1–2 | **Yes** (tabs are compiled into `Tabs.swift` / `Tabs.kt`) |
| Push registration and opening a room from a notification | 3 | **Yes** |

Until the tab ships, the web header can show a Messages icon with a badge, which works in older app builds.

#### Push registration (phase 3)

```mermaid
sequenceDiagram
    autonumber
    participant App as Native app
    participant OS as iOS / Android
    participant WV as Web view page
    participant API as Rails /push_devices
    participant APN as APNs / FCM

    WV->>App: bridge--push "register" (after sign-in)
    App->>OS: request notification permission
    OS-->>App: granted + device token
    App->>API: POST /push_devices {token, platform}<br/>(session cookie)
    API->>API: ApplicationPushDevice.upsert(owner: current_user)
    Note over API,APN: later, from Chat::NotifyJob
    API->>APN: notification {title, body, path: /chat/rooms/:id}
    APN-->>OS: deliver
    OS-->>App: user taps
    App->>WV: route to path
```

Sign-out must delete the device row (hook into the existing `sign_out` override in `ApplicationController`).

### 5.9 Moderation, safety and privacy

User-generated chat, and DMs in particular, brings obligations. Apple App Review Guideline 1.2 and Google Play's UGC policy both expect **reporting, blocking, a way to act on reports, and published contact info.**

| Feature | v1 behaviour |
|---|---|
| **Block** (`user_blocks`) | Hides the Message button both ways, rejects new DMs, hides the blocked person's messages in shared read channels (collapsed "Blocked reader"). |
| **Report** a message | Creates a `Chat::Report` and appears in the Administrate admin area (`/admin/chat_reports`) next to the existing dashboards. |
| **Remove** a message | The author can delete their own messages. Club owners and admins can delete in their read channels. Site admins can delete anywhere. Soft delete clears the body and leaves "message removed". |
| **Rate limiting** | Rails 8 `rate_limit` on `MessagesController#create` and `DirectsController#create` (new conversations per hour) |
| **Admin access to DMs** | Recommend: admins see **only reported messages** with nearby context, not arbitrary DMs. Say so in the privacy policy. |
| **Account deletion** | `User#before_destroy` already hands over clubs and reads. For chat: nullify `creator_id` (shown as "Deleted reader") or delete the user's messages. **Your decision** (§8). DM rooms where the other person is gone become read-only. |
| **Retention** | Decide whether read channels are kept forever (part of the club's history) or purged N months after the meetup. |

### 5.10 Internationalisation

All new UI strings go into `config/locales/{en,am,zh-CN,zh-TW}.yml` under `chat.*`. Message bodies are **not** translated in v1. `TranslationService` (DeepL) is already used for discussion questions, and a "Translate" action per message could reuse it later.

### 5.11 Performance on SQLite

- Chat traffic for book clubs is low: a few hundred messages a day even at many times today's size. SQLite in WAL mode handles that easily.
- Posting a message writes 1 insert and 2 small updates in one immediate transaction. Unread updates only touch memberships that are not already unread (a Campfire optimisation).
- Destroying a room with many messages is done in a job, one message per transaction, so the write lock isn't held for long (Campfire's `destroy_later` pattern).
- WebSockets are handled by Action Cable's event loop, not Puma threads. Thruster and kamal-proxy both pass WebSocket upgrades through.
- Solid Cable `message_retention: 1.day` is fine: the cable database is only a short-lived transport, and the chat history lives in the primary database.

---

## 6. Changes needed (file by file)

### New

```
backend/
├── app/channels/application_cable/{connection,channel}.rb
├── app/channels/chat/{room_channel,unread_channel}.rb
├── app/models/chat.rb                         # module, table_name_prefix "chat_"
├── app/models/chat/room.rb                    # base: readable_by?, postable_by?, read_only?
├── app/models/chat/rooms/{direct,read}.rb
├── app/models/chat/{membership,message,report}.rb
├── app/models/chat/direct_policy.rb           # who may DM whom
├── app/models/user_block.rb
├── app/controllers/chat/{inbox,rooms,directs,messages,reads,reports}_controller.rb
├── app/controllers/blocks_controller.rb
├── app/jobs/chat/{notify,destroy_room,email_digest}_job.rb
├── app/views/chat/...                         # inbox, room, _message, composer
├── app/javascript/controllers/chat/{composer,scroll,read_marker}_controller.js
├── app/dashboards/chat_report_dashboard.rb    # + admin controller
├── db/migrate/*_create_chat_tables.rb         # rooms, memberships, messages, reports
├── db/migrate/*_create_user_blocks.rb
└── test/{models,controllers,channels,system}/chat/...
```

### Changed

| File | Change |
|---|---|
| `config/routes.rb` | `/messages` inbox, `resources :rooms` under `namespace :chat`, `post "users/:id/message"`, block/unblock, admin `chat_reports` |
| `app/models/user.rb` | `has_many :chat_memberships`, `:chat_messages (dependent: :nullify)`, blocks, `blocked?(other)`. Extend `hand_over_clubs_and_reads` or add a sibling chat clean-up step |
| `app/models/book_read.rb` | `has_one :chat_room`, `after_create_commit :open_chat_room`, system message on schedule change and book selection |
| `app/models/book_read_rsvp.rb` | sync membership on status change |
| `app/models/book_club_member.rb` | `after_destroy_commit` revoke read-room memberships and reset connections |
| `app/controllers/users_controller.rb` + `users/show.html.erb` | Message button (uses `@shared_clubs` and `DirectPolicy`), Block in an overflow menu |
| `app/views/book_reads/show.html.erb`, `_section_nav` | Chat section link with unread dot |
| `app/views/layouts/*` | header Messages icon with live badge (`turbo_stream_from current_user, channel: Chat::UnreadChannel`) |
| `app/controllers/configurations_controller.rb` | path rule for `/chat/rooms/` (pull-to-refresh off) |
| `app/javascript/controllers/bridge/tab_bar_controller.js` | `badge` event |
| `config/locales/*.yml` | `chat.*` strings ×4 |
| `app/views/pages/privacy*`, `terms*` | messaging, moderation, retention |
| `config/recurring.yml` | `Chat::EmailDigestJob` (phase 2) |
| `ios/App/Models/Tabs.swift`, `android/.../Tabs.kt`, `TabBarComponent.*` | Messages tab and badge (phase 1–2 release) |
| `ios`/`android` push component, entitlements, Firebase config | phase 3 |
| `Gemfile` | `action_push_native` (phase 3 only). Nothing else. |

No changes to `config/deploy.yml`, Docker or infrastructure for phases 1–2.

---

## 7. Rollout plan

```mermaid
flowchart LR
    P0["Phase 0 (optional, now)<br/>Chat link field on reads<br/>(Telegram group stopgap)"]
    P1["Phase 1: Read channels<br/>tables, models, cable auth,<br/>room UI, inbox, header badge,<br/>report/delete, i18n<br/>behind feature flag"]
    P2["Phase 2: DMs<br/>profile button, DirectPolicy,<br/>blocks, email digest,<br/>optional Telegram notify,<br/>privacy policy update"]
    P3["Phase 3: Native<br/>Messages tab + badge,<br/>APNs/FCM via action_push_native,<br/>app store releases"]
    P0 --> P1 --> P2 --> P3
```

- **Feature flag.** Start with a per-club allow-list (for example a boolean on `book_clubs`, set in admin) so one or two real clubs can try read channels before everyone does.
- **Success signals** (consistent with `PRODUCT.md`, no invented targets): share of new reads whose channel has at least one message from someone other than the host, RSVP rate before and after, and the number of reports filed.

---

## 8. What I need from you

### Decisions (please answer in the PR review)

| # | Decision | My default |
|---|---|---|
| D1 | **Campfire or native module?** | Native module (Option C) |
| D2 | Ship read channels before DMs? | Yes |
| D3 | Who can start a DM? | Only people who share a club (or already have a conversation) |
| D4 | Who joins a read channel automatically? | Host, club admins, RSVP going/waitlisted. Others can join. |
| D5 | Can non-members read a **public** club's read channel? | No: read access for club members only, even in public clubs (chat feels private even when the club isn't) |
| D6 | When does a read channel become read-only? | 14 days after the meetup |
| D7 | Do swap reads get a channel? | Yes |
| D8 | On account deletion: keep messages as "Deleted reader" or delete them? | Keep in read channels (club history), delete in DMs |
| D9 | Retention of read-channel history | Keep indefinitely |
| D10 | Can site admins read DMs? | Only reported messages |
| D11 | Add a 5th "Messages" tab in the apps? | Yes, in phase 3's release (header badge until then) |
| D12 | Spoiler markup (`\|\|spoiler\|\|`) in read channels? | Nice-to-have in phase 1 if cheap. Book chat attracts spoilers. |

### Accounts, credentials and setup (only you can do these)

| Item | When | Details |
|---|---|---|
| **Apple APNs key** | Phase 3 | Apple Developer → Keys → new key with APNs → `.p8` file, Key ID, Team ID (`APPLE_TEAM_ID` is already a secret). Enable the Push Notifications capability on the App ID. |
| **Firebase project** | Phase 3 | Create it, add the Android app (`et.netale.litloop`), download `google-services.json`, create a service account key for FCM HTTP v1. |
| New Kamal secrets | Phase 3 | e.g. `APNS_KEY`, `APNS_KEY_ID`, `FCM_PROJECT_ID`, `FCM_CREDENTIALS` in `.kamal/secrets` and `config/deploy.yml` `env.secret` |
| App Store / Play releases | Phase 1–3 | Messages tab, push. Update App Privacy ("Messages" data type) and Play Data safety forms. |
| **Privacy policy and Terms** | Before phase 2 | Messaging, what admins can see, retention, blocking and reporting, contact for abuse. |
| Moderation owner | Before phase 1 | Who reviews `/admin/chat_reports`, and how quickly (App Review asks for "timely" responses to reports). |
| Telegram bot consent (optional) | Phase 2 | Decide whether Telegram Login should ask for `request_access: write` so the bot can send chat notifications. |
| Pilot clubs | Phase 1 | Pick 1–2 friendly clubs for the feature flag. |

### If you choose Campfire anyway (Option A)

You would additionally need to: set up `chat.litloop.club` DNS and TLS, run a second Kamal service or accessory (Campfire image, VAPID keys, its own `SECRET_KEY_BASE`, SMTP), approve a long-lived fork of `basecamp/once-campfire` with the eight changes listed in [§3](#option-a-run-campfire-next-to-litloop-sidecar), and own rebasing it. I'd suggest timeboxing a spike first: prove SSO and provisioning end-to-end in the iOS app before committing.

---

## 9. Risks and open questions

| Risk | Mitigation |
|---|---|
| Chat competes with the clubs' existing Telegram groups and nobody uses it | Pilot with a feature flag. Value comes from being **tied to the read** (RSVP list, questions and logistics in one place), which a Telegram group can't do. |
| Moderation load / App Store rejection for UGC | Ship block, report and delete in the **first** release. Shared-club DM restriction. Rate limits. |
| Web view chat feels worse than a native chat app (keyboard, scroll anchoring) | Budget time for iOS/Android testing of the composer. If needed, a native screen for the room only (Hotwire Native supports native screens per path) is a contained upgrade. |
| SQLite write contention | Small writes, cable on a separate database, destroy jobs one message at a time. Revisit only if chat volume grows by orders of magnitude. |
| Notification fatigue | Debounce, per-room throttle (`last_notified_at`), involvement levels, email digest instead of per-message email. |

---

## Appendix: Campfire patterns to borrow

Campfire is MIT-licensed. Where code is copied rather than just used as inspiration, keep the copyright notice in a comment or in `NOTICE`.

| Pattern | Campfire source | How we use it |
|---|---|---|
| Room STI with a singleton DM room per member set | `app/models/rooms/direct.rb` | `Chat::Rooms::Direct`, with a unique `direct_key` instead of `HAVING COUNT` |
| Membership `involvement` (`invisible/nothing/mentions/everything`) and `unread_at` | `app/models/membership.rb` | Same, without `invisible` |
| Only mark memberships unread if they aren't already | `Room#unread_memberships` | Same |
| `client_message_id` for optimistic and idempotent posting | `app/models/message.rb` | Same, unique per room |
| Reset a user's cable connections on revoke | `Membership after_destroy_commit` / `User#reset_remote_connections` | Same, via `ActionCable.server.remote_connections` |
| Destroy a room's messages in a job, one per transaction | `Room#destroy_later`, `Room::DestroyJob` | `Chat::DestroyRoomJob` |
| Paginating around a message (`@:message_id` deep links) | `Message::Pagination`, `rooms/:id/@:message_id` | Links from notifications open at the message |
| Bot API with per-bot keys | `messages/by_bots` | Not v1. Possible later for "LitLoop bot" announcements. |
