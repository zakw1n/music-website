---
name: add-track
description: Add a song to the favourite-music site from a single link. Use whenever the user shares a music URL (Bandcamp, SoundCloud, YouTube, etc.) to add to this site, typically with a genre and a one-line note. Scrapes the page's cover art via the Firecrawl CLI, downloads it locally, and inserts a fully-formed card (with cover, genre label, title, artist, note) into index.html — adding a new genre filter chip if needed.
---

# Add Track

Turns a music link into a new card on `index.html`, complete with downloaded album art.

## When to use
The user drops a music link to add to the site. They'll usually also give a **genre** and a short **note** ("absolute banger!", a memory, etc.). If they give *only* a URL, scrape title/artist automatically and ask for the genre + note (those can't be inferred reliably).

## Prerequisites
- Firecrawl CLI must be installed and authenticated. Check with `firecrawl --status`. If not authenticated, ask the user to run `! npx -y firecrawl-cli init -y --browser`.

## Steps

1. **Fetch the cover.** From the project root run:
   ```bash
   scripts/fetch-cover.sh "<URL>"
   ```
   It scrapes the page, downloads the artwork to the next `images/cover-NN.jpg`, and prints JSON: `{ index, cover, image_url, ogTitle, site, url, embed, embed_kind }`. `embed` is the official embedded-player URL (Bandcamp/YouTube/SoundCloud/Spotify) and `embed_kind` is `bandcamp`/`youtube`/`soundcloud`/`spotify`. If it errors (no `og:image`), tell the user and stop — don't fabricate a cover.

   - **Spotify** is a special case: its pages block the Firecrawl scraper, so the script falls back to Spotify's `oembed` API for the cover + title and builds an `open.spotify.com/embed/<type>/<id>` player URL. Spotify embeds render taller (track ~152px, album/playlist ~352px) — `style.css` sets `data-embed-kind="spotify"` to 352px. Note Spotify embeds only play 30-second previews unless the listener is logged in.

2. **Resolve title & artist.**
   - Prefer values the user gave.
   - Otherwise parse `ogTitle`: Bandcamp is `"TITLE, by ARTIST"`; SoundCloud is often `"TITLE by ARTIST"`; YouTube varies (`"TITLE - ARTIST"` or just a title). When ambiguous, state your assumption so the user can correct it.

3. **Resolve the genre slug.** Reuse an existing chip slug when the genre already exists. Current slugs:
   | Genre | slug |
   |---|---|
   | Darkpsy | `darkpsy` |
   | Forest | `forest` |
   | Psytrance | `psytrance` |
   | Psytech | `psytech` |
   | Trance | `trance` |
   | Techno | `techno` |
   | Downtempo | `downtempo` |
   | Ambient | `ambient` |
   | Drum & Bass | `dnb` |
   | Rock | `rock` |
   | Soft Rock | `softrock` |
   | House | `house` |
   | UK Garage | `garage` |
   | Dance | `dance` |
   | Experimental | `experimental` |
   | Breakbeat | `breakbeat` |

   This table can drift as chips are added. `index.html` is the source of truth — confirm with:
   ```bash
   grep -o 'data-filter="[a-z]*"' index.html | sed 's/.*="//;s/"//'
   ```
   If it disagrees with the table above, trust the grep and update the table in the same commit.

   For a **new** genre: pick a short lowercase slug (no spaces/symbols), and add a chip to the `<section class="filters">` block before its closing `</section>`:
   ```html
   <button class="chip" data-filter="SLUG">Display Label</button>
   ```

4. **Insert the card** immediately before the grid's closing `</section>` (the one right before `<footer class="foot">`), using this template. The genre's **display label** goes in `card-platform`; `data-tags` / `src` use the slug + returned index; `data-embed` / `data-embed-kind` come from the script's `embed` / `embed_kind`. The cover is a play button (inline player); the title links out to the source:
   ```html
   <article class="card" data-tags="SLUG">
     <button class="card-play" data-embed="EMBED_URL" data-embed-kind="EMBED_KIND" aria-label="Play TITLE">
       <img class="card-cover" src="images/cover-NN.jpg" alt="TITLE cover" loading="lazy" />
       <span class="play-badge" aria-hidden="true">&#9654;</span>
     </button>
     <div class="card-body">
       <span class="card-platform">Display Label</span>
       <h2 class="card-title"><a href="URL" target="_blank" rel="noopener">TITLE</a></h2>
       <p class="card-artist">ARTIST</p>
       <p class="card-note">NOTE</p>
     </div>
   </article>
   ```
   If `embed` is empty (rare — unknown platform), omit the `<button>` wrapper and fall back to a plain `<img class="card-cover">` so the card still shows its art.

5. **Confirm** to the user: title, artist, genre, new total card count, and whether a new chip was added.

## Conventions
- Covers are stored **locally** in `images/` and committed (no hotlinking).
- HTML-escape `&` as `&amp;` in titles/artists/notes (e.g. "Drum &amp; Bass").
- Notes are the user's voice — keep them verbatim, only fixing obvious typos.
- **Dedupe:** if the URL is already in `index.html`, don't add a second card — update the existing card's note instead.
- The footer track count is computed by `script.js` at runtime, so no manual count edit is needed.
- `.firecrawl/` is the scrape cache and is gitignored.
- **YouTube embeds** play inline via the IFrame API. If a video blocks off-site embedding (VEVO uploads, "Artist - Topic" auto-generated art tracks), `script.js` catches the player `onError` and the card falls back to a "Watch on YouTube" overlay automatically — no per-card handling needed.
