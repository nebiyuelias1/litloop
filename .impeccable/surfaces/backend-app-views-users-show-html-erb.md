---
version: 1
slug: "backend-app-views-users-show-html-erb"
primary_target: "backend/app/views/users/show.html.erb"
related_targets: ["backend/app/controllers/users_controller.rb"]
---

# Member profile (/users/:id, /profile)

Scope: the member profile, reached by clicking any avatar; also the signed-in member's own profile. Mode: Operate.
Job: answer "who is this reader?" and, for a visitor, where your paths cross. Clubs, club reads and reviews sit in tabs (Clubs open by default) so the page stays short on phones and matches the club page. Own profile keeps a gear (Settings) icon button in the header; sign out lives in Settings.
Constraints: no social-media patterns (follower counts, stat tiles, activity feed); private clubs and their reads stay hidden from viewers who cannot see the club; no email on other members' profiles.
Steers from the decision round: the decorative gradient banner is removed (it had no job); no "Reads with" line in the header, since the Clubs panel already lists clubs.

## Direction contract

THESIS: A bookplate names the owner. The profile opens on a quiet Book Page panel that says who this reader is, then sets clubs beside shelf so both halves of their reading life weigh the same. It refuses the social profile: no cover banner, no metric tiles, no feed.
OWN-WORLD: Vellum page, Book Page panels with 1px Deckle Edge hairlines, 24px header panel and 16px section panels, serif name and section heads, Ethiopic-first sans for everything else, Deep Spruce links and actions, Oxblood only in rating stars and the club initial seals. Real covers at 2:3 with cloth-binding fallbacks. Readers drawn by ReaderAvatar when there is no photo.
STORY: A member clicks an avatar from a review or a members list, recognises the person at once (avatar, name, joined), sees their clubs and books side by side, then reads what they thought. On their own profile they find the gear to Settings, which also holds sign out.
FIRST VIEWPORT: 56rem column. Header panel: 128px avatar left, serif name, joined date, one dot-separated facts line (clubs · reads · rated), and for visitors "In <club> with you"; own profile adds a gear (Settings) icon button top right. Below: underline tabs Clubs · Reads · Reviews with count pills (hidden at zero), the open tab mirrored in ?tab=. Clubs: rows with seal, role, members, public/private, member since, next read. Reads: Coming up (session cards) and Past club reads (club, date, place, hosted/RSVP'd, member's stars). Reviews: book-led rows. "Show more" loads further pages in place.
FORM: Bookplate header over a tabbed body (tabs replaced the clubs-beside-shelf two-up after the user's shape round); refined from the re-roll's dealt lead (position 4 of the re-roll list) with the user's steer. seed:1d054e0b7993b2c4
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
