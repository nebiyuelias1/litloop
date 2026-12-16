---
name: LitLoop
description: A fresh, literary operating system for book clubs.
colors:
  deep-spruce: "#134e4a"
  primary-contrast: "#ffffff"
  oxblood: "#8c3130"
  accent-contrast: "#ffffff"
  vellum: "#f6f1e7"
  book-page: "#fdfbf6"
  ink: "#282219"
  faded-ink: "#55483a"
  faded-marginalia: "#766854"
  deckle-edge: "#e3dbc9"
typography:
  display:
    fontFamily: "Playfair Display, Georgia, serif"
    fontSize: "2.5rem"
    fontWeight: 400
    lineHeight: 1.1
  headline:
    fontFamily: "Playfair Display, Georgia, serif"
    fontSize: "1.5rem"
    fontWeight: 700
    lineHeight: 1.25
    letterSpacing: "-0.01em"
  title:
    fontFamily: "Playfair Display, Georgia, serif"
    fontSize: "1.25rem"
    fontWeight: 700
    lineHeight: 1.25
    letterSpacing: "-0.01em"
  body:
    fontFamily: "Noto Sans Ethiopic, Inter, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "Noto Sans Ethiopic, Inter, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 600
    lineHeight: 1
    letterSpacing: "0.05em"
  email-body:
    fontFamily: "-apple-system, BlinkMacSystemFont, Segoe UI, Roboto, Helvetica, Arial, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.6
  email-headline:
    fontFamily: "Georgia, Times New Roman, serif"
    fontSize: "1.5rem"
    fontWeight: 700
    lineHeight: 1.25
rounded:
  lg: "8px"
  xl: "12px"
  "2xl": "16px"
  "3xl": "24px"
  full: "9999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  lg: "24px"
  xl: "32px"
  "2xl": "48px"
components:
  button-primary:
    backgroundColor: "{colors.deep-spruce}"
    textColor: "{colors.primary-contrast}"
    rounded: "{rounded.lg}"
    padding: "8px 16px"
  button-primary-hover:
    backgroundColor: "#10423f"
  button-secondary:
    backgroundColor: "transparent"
    textColor: "{colors.deep-spruce}"
    rounded: "{rounded.lg}"
    padding: "8px 12px"
  input-field:
    backgroundColor: "{colors.book-page}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    height: "40px"
    padding: "8px 12px"
  search-field:
    backgroundColor: "{colors.book-page}"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    height: "48px"
    padding: "14px 16px 14px 56px"
  card-reading:
    backgroundColor: "{colors.book-page}"
    textColor: "{colors.ink}"
    rounded: "{rounded.3xl}"
    padding: "16px"
  card-book:
    backgroundColor: "{colors.vellum}"
    textColor: "{colors.ink}"
    rounded: "{rounded.xl}"
  stamp-club-read:
    backgroundColor: "{colors.oxblood}"
    textColor: "{colors.accent-contrast}"
    rounded: "{rounded.lg}"
    padding: "4px 8px"
  badge-status:
    backgroundColor: "{colors.vellum}"
    textColor: "{colors.faded-ink}"
    rounded: "{rounded.lg}"
    padding: "4px 8px"
  nav-bottom:
    backgroundColor: "{colors.book-page}"
    textColor: "{colors.faded-ink}"
    height: "64px"
---

# Design System: LitLoop

## Overview

**Creative North Star: "The Circulating Library"**

LitLoop reads as a small circulating library that happens to run itself: a vellum ground, warm book-page catalogue cards, deep-spruce structure, and a single oxblood stamp. The library metaphor is functional rather than decorative. Books are catalogued, clubs are registered, and every read is stamped with a date and a place. The mood is warm, papered, and quietly social; the interface never performs bookishness with props.

Density is moderate and task-led. An organizer should see the live read, its meetup, and its RSVP state without hunting, while a reader should feel invited into the next gathering rather than dropped into a feed. Freshness comes from the palette, the serif headings over an Ethiopic-first sans, the humane rounding, and real covers. Deep Spruce carries structure. Oxblood marks the read that is currently alive, like a wax seal on a fresh invitation.

This system is explicitly not a generic SaaS dashboard, not corporate library software, not sepia cosplay, and not a social feed. The scheduled read outranks the metric tile, the engagement badge, and the infinite scroll.

**Key Characteristics:**
- Vellum page ground, Book Page sheet surfaces, Deep Spruce structure.
- One Oxblood accent, used sparingly as a stamp, a wax seal, and a live-read signal.
- Serif headings in the Playfair Display/Georgia register over an Ethiopic-first humanist sans.
- Soft radius ladder (8/12/16/24px) with hairline Deckle Edge borders.
- Tonal depth, not shadow-based hierarchy; shadows belong to floating layers.
- Reading-first columns and a mobile bottom navigation built for thumbs.
- Real book covers and club identity carry the imagery.

## Colors

A warm paper-and-ink palette with a single oxblood accent: quiet enough for everyday club administration, and it belongs to the bookish world the product serves. Deep Spruce against Vellum with an Oxblood stamp is the palette of a bookplate or a classic publisher's binding.

### Primary
- **Deep Spruce** (`deep-spruce`): Navigation chrome, primary actions, links, active tab underlines, and structural borders. It is the ink of the system, not its atmosphere — the banker's-lamp green of a study wall.
- **Primary Contrast** (`primary-contrast`): Text and icons on Deep Spruce; never used as a page surface.

### Secondary
- **Oxblood** (`oxblood`): The live-read signal. Metadata icons on reading cards, club names in card headers, capacity bars, hover emphasis, and small section labels, the clubs-reading stamp on catalogue covers, and text selection. It is a stamp, not a wash — book-cloth red, wax-seal red.
- **Accent Contrast** (`accent-contrast`): Text placed on a solid Oxblood field.

### Neutral
- **Vellum** (`vellum`): The page ground, empty states, inset panels, and quiet wells. Warm book paper, not yellowed newsprint. Never replace it with pure white for a page background.
- **Book Page** (`book-page`): Cards, dialogs, dropdowns, inputs, and any surface that should read as a well-kept page laid on the vellum.
- **Ink** (`ink`): Primary body and heading text. A warm, brown-black iron-gall ink, softer than pure black.
- **Faded Ink** (`faded-ink`): Secondary text, authors, descriptions, and supporting metadata.
- **Faded Marginalia** (`faded-marginalia`): Tertiary hints, placeholders, disabled metadata, and empty-state icons.
- **Deckle Edge** (`deckle-edge`): Hairline borders, dividers, table rules, and input outlines — the aged edge of a paper sheet, not a cool gray.

### Named Rules
**The One Oxblood Accent Rule.** Oxblood is a stamp, not a surface. Keep it under roughly 10% of any screen. Use it for the live read, small emphasis, metadata icons, and hover; never as a large background fill.

**The Vellum Ground Rule.** Pages sit on Vellum. Sheets, cards, and inputs sit on Book Page. That contrast is the primary depth cue; do not flatten it by making the page white.

**The Spruce Is Structure Rule.** Deep Spruce carries navigation, primary actions, and links. Body copy stays Ink so the page reads as text first and chrome second.

## Typography

**Display Font:** Playfair Display (with Georgia, serif)
**Body Font:** Noto Sans Ethiopic (with Inter, sans-serif)
**Label Font:** Noto Sans Ethiopic / Inter, same as body, at label scale

**Character:** Headings and card titles are set in the serif register — Playfair Display leads the stack but is not webfont-loaded, so Georgia, the ubiquitous book serif, is what renders in practice — applied through the tokenized `title` / `title-sm` / `title-lg` utilities. Serif headings over a warm paper ground do as much for the bookish feel as the palette itself. Interface text stays in the humanist, Ethiopic-first sans, which reads like a well-printed catalogue rather than a startup UI.

**Email stack:** Email templates cannot load webfonts, so the mailer layout documents its own fallback stack: headings in `Georgia, "Times New Roman", serif`, body in `-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif`. This is the websafe expression of the two-register system, not a brand addition.

### Hierarchy
- **Display** (400, 2.5rem, 1.1): Editorial moments and future title pages only. Not for interface headings, controls, or body copy.
- **Headline** (700, 1.5rem, 1.25, -0.01em): Serif. Page titles such as Discover Books, a club name, a read title, and dialog headings.
- **Title** (700, 1.25rem, 1.25, -0.01em): Serif. Card titles, section headings, and reading-session names. The 1rem `title-sm` step is used inside compact cards.
- **Body** (400, 1rem, 1.5): Descriptions, questions, and long-form reading. Secondary body drops to 0.875rem; metadata and hints drop to 0.75rem.
- **Label** (600, 0.75rem, 1, 0.05em, uppercase): Micro-headings such as Meetup Details, club names in card headers, and status labels. Keep uppercase labels short.

### Named Rules
**The Ethiopic-First Rule.** Every sans stack leads with Noto Sans Ethiopic, then Inter. Never reorder the stack or substitute a Latin-first fallback; the multilingual product depends on this order. Ethiopic and CJK headings fall through the serif stack to the platform serif, which is an acceptable bookish register.

**The Two-Register Rule.** Headings and card titles use the serif register (Playfair Display with Georgia fallback) via the title utilities. Body copy, controls, labels, and metadata stay in the Ethiopic-first sans. Never set body copy or controls in the serif.

## Layout

The page shell is a centered container with `16px` gutters on small screens, `24px` at `sm`, and `32px` at `lg`, plus `24px` vertical padding. Reading surfaces stay narrow: the home stream uses a `56rem` column, club pages `42rem`, book-read pages `56rem`, and forms `28rem`. The search hero maxes out at `900px`. The page should feel like a reading room, not a full-bleed dashboard.

The desktop header is sticky, `64px` tall, with a `1px` Deep Spruce bottom border and a vellum background. Below `640px`, primary navigation moves to a fixed `64px` bottom bar with four equal thumb targets; the top bar reduces to brand and account. Main content reserves `64px` of bottom padding on mobile so the bar never covers the last action.

Card and section rhythm is built on a `4px` base: `8px` inside labels, `16px` card padding, `24px` between related blocks, `32px` between sections, and `48px` between major streams. The catalogue grid runs two columns, then three at `640px`, four at `1024px`, and five at `1280px`, with `16px` column gaps (`24px` from `640px`) and `32-40px` row gaps. Club carousels use `320px` items. Dense admin tables keep `16px` row padding by default and `12px` in compact mode.

### Named Rules
**The Reading Column Rule.** Club and read surfaces stay between `42rem` and `56rem` wide. Do not stretch a reading page to the full viewport; line length and focus matter more than filling the screen.

**The Thumb Zone Rule.** Below `640px`, primary navigation lives in the fixed bottom bar. Do not duplicate the full desktop menu into a cramped top row.

## Elevation & Depth

Depth is tonal. The vellum page, the Book Page surface, and the `1px` Deckle Edge border do the work that shadows would do in another system. Cards are flat at rest. Menus, dialogs, popovers, and toasts are the only layers allowed to detach, and they use a soft, large-radius shadow to signal that they float above the page.

Observed card shadows (`shadow-xs`, `shadow-sm`, `shadow-card`) are residual softness from the incumbent implementation, not an elevation hierarchy. New work should not add shadow-based rank to cards, panels, or sections; if a shadow is removed and the hierarchy survives, the hierarchy is correct.

### Shadow Vocabulary
- **Overlay lift** (`0 20px 25px -5px rgb(0 0 0 / 0.1), 0 8px 10px -6px rgb(0 0 0 / 0.1)`): Dropdowns, dialogs, popovers, and toasts only.
- **Residual card softness** (`0 1px 2px rgb(0 0 0 / 0.05)`): Existing cards and buttons. Keep it subtle; do not extend it to new surfaces.
- **Card shadow token** (`--shadow-card`: `0 10px 15px -3px rgba(0,0,0,0.1), 0 4px 6px -2px rgba(0,0,0,0.05)`): Still applied to the current reading card and the past-reads panel. Legacy; remove it when those components are next touched rather than reusing it.
- **Known exceptions:** the book-detail cover and the auth panels (from `640px`) carry the overlay lift. They predate the Tonal Depth Rule; do not copy them.

### Named Rules
**The Tonal Depth Rule.** Separate surfaces with vellum/surface contrast and hairline borders. Do not introduce shadow-based hierarchy.

**The Overlay Exception Rule.** Shadows belong only to floating layers, where they signal detachment from the page. A card is not a floating layer.

## Shapes

The form language is soft but not bubbly: a deliberate radius ladder rather than one global value. Controls use `8px` (rounded-lg), small cards and chips `12px` (rounded-xl), standard cards and inputs with a card frame `16px` (rounded-2xl), and reading panels, dialogs, and hero banners `24px` (rounded-3xl). Full pills are reserved for the search field, avatars, status dots, and compact filter tabs.

Borders are hairlines in Deckle Edge, never black or high-contrast. Images are clipped to their containers with `object-cover`; covers zoom slightly on hover while the card frame stays still. There are no hard outlines, heavy strokes, or ornamental corner devices.

### Named Rules
**The Soft Corner Rule.** Use the `8/12/16/24px` ladder. Reserve full pills for search, avatars, dots, and compact tabs; do not pill every control.

**The No Hard Outline Rule.** Borders are `1px` Deckle Edge. Dividers use the same hairline. Never introduce black rules or heavy structural strokes.

## Components

### Buttons
- **Character:** Tactile and confident. Buttons press, not bounce; the motion is a small acknowledgement, not a performance.
- **Shape:** `8px` radius (rounded-lg), `1px` transparent border, `8px 16px` padding, `14px` medium label, `0 1px 2px` softness.
- **Primary:** Deep Spruce fill with Primary Contrast text. Hover mixes 15% black into Deep Spruce (the `button-primary-hover` token); active scales to `0.98`; focus-visible shows a `2px` Deep Spruce outline with `2px` offset.
- **Secondary:** Transparent fill, Deep Spruce text, muted Deep Spruce border. Hover shifts the label to Oxblood.
- **Ghost / Icon:** DaisyUI ghost treatment for icon-only controls, with the same focus outline. Negative actions use an error-tinted outline, never a solid red fill.
- **Width:** Forms default to full width; card actions are full width inside the card. Use the `lg` size (`48px` height) for the single primary action on auth forms.

### Inputs / Fields
- **Character:** Calm and legible. A field is a sheet with a hairline edge, not a glowing control.
- **Style:** DaisyUI fieldset with a `14px` medium label, optional `12px` Required marker in error color, Book Page field, `8px` radius, `1px` Deckle Edge border, `40px` height.
- **Focus:** Border shifts to Deep Spruce with a `2px` primary ring at 20% opacity. The ring is always visible on keyboard focus.
- **Placeholder:** Faded Marginalia (`content-muted`, 5.2:1 on Book Page), set once for every `.input` and `.textarea`; never DaisyUI's default grey.
- **Hints / Errors:** `12px` Faded Marginalia hint below the field; `12px` error text in the semantic error color. Password fields get a quiet eye toggle at 70% opacity.
- **Select / Textarea:** Same field shell. Select uses the native chevron and keeps the same radius and focus ring; textarea uses relaxed line height and a `16px` radius when framed as a card.

### Cards / Containers
- **Book card:** No card frame. The cover sits on the vellum in a tall `2:3` frame, the proportion of a printed book; wider scans fill it with object-cover and lose a little at the sides with a `12px` radius and a `1px` Deckle Edge border, like a book shelved face-out; serif title, author, and a quiet metadata line (rating and review count only when they exist, then year) sit below. A small Oxblood stamp on the cover counts the clubs reading the book now (meetup still ahead), e.g. "2 clubs reading"; clubs whose meetup has passed appear quietly in the metadata line as "Read by N clubs". Books without a cover show a plain-cloth binding: the title in serif on a themed band. Hover lifts the cover `4px` and lifts the title to Deep Spruce.
- **Club card:** Book Page, `16px` radius, `1px` Deckle Edge border, no cover band. The club seal (`club_avatar`, `56px`) sits beside the serif name and a facts line (member faces when visible, member count, Public or Private with a lock); the description (two lines) and, for viewers who may see it, the next read with an Oxblood calendar icon follow. The card follows its container, not the page: stacked with a full-width action in a `320px` carousel slot or on a phone, a row with a `160px` action column from a `36rem` container. A stretched link makes the whole card clickable at `z-10`; membership buttons sit above it at `z-20`. Hover shifts the border toward Deep Spruce and the name to Deep Spruce.
- **Reading card:** Book Page, `24px` radius, `16px` padding, `112px` cover, Oxblood metadata icons, and a capacity bar when the read has a maximum. This is the signature container; it should feel like a catalogue card with a live wax seal.
- **Panel:** Book Page or Vellum, `16-24px` radius, `1px` Deckle Edge border, `24-32px` internal padding. Section dividers use the same hairline.

### Chips / Tabs
- **Status badge:** `8px` radius, `4px 8px` padding, `12px` medium text. Neutral badges use Vellum with Faded Ink text; club privacy badges use an Oxblood tint at 15% with a 40% oxblood border.
- **Section tabs:** Underline tabs with a `2px` active border in Ink, `14px` medium labels, and a quiet Oxblood count pill. They are not boxed.
- **Filter chips:** Single-select scope chips under a list's search field (clubs page: My Clubs, All Clubs, Meeting Soon, Open to Join). Full pills, `44px` tall, `14px` medium; inactive is Book Page with a Deckle Edge border and Faded Ink text, active is Deep Spruce fill with Primary Contrast text and `aria-current`. They wrap onto a second row on narrow screens rather than scrolling out of view. The search field above them is the standard input (`components/_input`), not the Search Hero pill.

### Navigation
- **Desktop header:** Vellum, sticky, `64px`, `1px` Deep Spruce bottom border. The logo is the primary brand element; links use `14px` medium text, Deep Spruce default, Oxblood hover, and solid icons when active.
- **Dropdowns:** Book Page, `16px` radius, `1px` Deep Spruce border, `20px` overlay shadow. Menu items use `14px` text with `16px` icon slots.
- **Mobile bottom nav:** Book Page, `64px`, `1px` Deckle Edge top border, four equal columns. Icons are `24px`; labels are `11-12px`. Active is Deep Spruce with a semibold label and solid icon; inactive is Faded Ink with an Oxblood hover.
- **Footer:** Vellum with a `1px` Deep Spruce top border. Logo at `24px` height, `14px` links, Deep Spruce default, Oxblood hover.

### Dialogs / Overlays
- **One sheet:** every dialog renders through `shared/_dialog`; never hand-roll a `<dialog>` or override its shell. Pick a width with `size:` (`:md` 28rem, `:lg` 42rem for lists).
- **Shape:** Below `640px` a full-width bottom sheet (top corners `16px`, flush sides, bottom padding clears the safe area); from `640px` a centered card, `16px` radius. Book Page, `1px` Deckle Edge border, `20-24px` padding, max height `85dvh`. Never cap the width below `640px`: DaisyUI's bottom sheet right-aligns a narrower box.
- **Header / Footer:** Title is `18px` bold serif Ink and takes focus on open. The close control is a `40px` ghost circle with a drawn `20px` X (never a ✕ glyph), aligned to the title. Footers separate with a `1px` Deckle Edge rule; on phones their buttons stack full width.
- **Behavior:** The body scrolls inside the dialog while the header and footer stay fixed. The backdrop is the DaisyUI modal backdrop, not a custom blur.

### Signature Components
**The Reading Card.** The system's central object: cover, club name in oxblood uppercase, title in serif, author, meetup time and location with oxblood icons, RSVP action, and an oxblood capacity bar. It is a catalogue card made live with a wax seal. Every read surface should echo this hierarchy even when the layout changes.

**The Search Hero.** A full pill (`9999px`) on Book Page, `48px` tall, with a `24px` search icon inset at `20px` and a soft focus shadow. It is the one place where a pill is allowed to dominate. On the library page it sits in the `42rem` header column rather than its full width.

## Do's and Don'ts

### Do:
- **Do** start pages on Vellum and place Book Page sheets on top.
- **Do** keep Deep Spruce for structure and actions, and Oxblood for the live read and small emphasis.
- **Do** set headings in the serif register and all interface text in the Ethiopic-first sans stack.
- **Do** use the radius ladder: `8px` controls, `12px` small cards, `16px` cards, `24px` panels and dialogs, full pills for search and avatars.
- **Do** use `1px` Deckle Edge borders and tonal contrast for depth.
- **Do** preserve the `42-56rem` reading column for club and read pages.
- **Do** give every interactive element a visible Deep Spruce focus ring.
- **Do** use real book covers and club images; keep placeholders quiet and icon-led.
- **Do** keep uppercase for short labels and micro-headings only.

### Don't:
- **Don't** use pure white page backgrounds, pure black text, or cool slate text tones.
- **Don't** add shadow-based elevation to cards, panels, or sections.
- **Don't** use gradients beyond the hero fallback and the profile banner.
- **Don't** introduce new brand hues; success, error, and warning colors are semantic only.
- **Don't** use sepia paper textures, script fonts, leather-and-candle imagery, or faux-vintage props.
- **Don't** turn the product into a dashboard of metric tiles or an infinite social feed.
- **Don't** set body copy, controls, or metadata in the serif.
- **Don't** pill every button; pills are for search, avatars, dots, and status chips.
- **Don't** nest a button inside a card anchor; use a stretched link with controls above it.
