#!/usr/bin/env bash
#
# fetch-cover.sh <url>
#
# Scrapes a music URL (Bandcamp / SoundCloud / YouTube / etc.) with the
# Firecrawl CLI, grabs its og:image artwork, downloads it to the next
# images/cover-NN.jpg slot, and prints a JSON summary the caller uses to
# build the card.
#
# Output (stdout, JSON):
#   { "index": "50", "cover": "images/cover-50.jpg", "image_url": "...",
#     "ogTitle": "...", "site": "Bandcamp", "url": "..." }
#
# Exits non-zero with an error on stderr if no artwork is found.

set -euo pipefail

if [ $# -lt 1 ]; then
  echo "usage: fetch-cover.sh <url>" >&2
  exit 2
fi
url="$1"

# Always operate from the project root (this script lives in scripts/).
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
mkdir -p .firecrawl images

if ! command -v firecrawl >/dev/null 2>&1; then
  echo "ERROR: firecrawl CLI not installed. Run: npx -y firecrawl-cli init -y --browser" >&2
  exit 3
fi

# Next index = highest existing cover number + 1, zero-padded to 2 digits.
last=$(ls images/cover-*.jpg 2>/dev/null \
        | sed -E 's/.*cover-0*([0-9]+)\.jpg/\1/' | sort -n | tail -1 || true)
nn=$(printf '%02d' $(( ${last:-0} + 1 )))
json=".firecrawl/cover-$nn.json"

host=$(printf '%s' "$url" | sed -E 's#https?://([^/]+)/.*#\1#')
kind=""; embed=""; img=""; ogtitle=""; site=""

if printf '%s' "$host" | grep -q 'spotify\.com'; then
  # Spotify blocks the scraper, so use its oEmbed API for cover + title, and
  # build the official embed URL (open.spotify.com/embed/<type>/<id>).
  kind="spotify"; site="Spotify"
  oembed=$(curl -s "https://open.spotify.com/oembed?url=${url}")
  ogtitle=$(printf '%s' "$oembed" | jq -r '.title // empty')
  thumb=$(printf '%s' "$oembed" | jq -r '.thumbnail_url // empty')
  # Upgrade the oEmbed thumbnail to the full-size cover (b273 = 640px).
  img=$(printf '%s' "$thumb" | sed -E 's#image-cdn-[a-z]+\.spotifycdn\.com/image/ab67616d[0-9a-f]{8}#i.scdn.co/image/ab67616d0000b273#')
  path=$(printf '%s' "$url" | sed -E 's#https?://[^/]+/##; s#\?.*##')
  embed="https://open.spotify.com/embed/${path}"
  if [ -z "$img" ]; then
    echo "ERROR: Spotify oEmbed returned no thumbnail for $url" >&2; exit 5
  fi
else
  # Scrape and pull metadata.
  firecrawl scrape "$url" --format markdown --json -o "$json" >/dev/null 2>&1 || {
    echo "ERROR: firecrawl scrape failed for $url" >&2; exit 4; }

  img=$(jq -r '.metadata.ogImage // .metadata["og:image"] // empty' "$json")
  ogtitle=$(jq -r '.metadata.ogTitle // .metadata["og:title"] // empty' "$json")
  site=$(jq -r '.metadata.ogSiteName // .metadata["og:site_name"] // empty' "$json")

  if [ -z "$img" ]; then
    echo "ERROR: no og:image found for $url" >&2
    exit 5
  fi

  # Resolve the official embedded-player URL for inline playback.
  case "$host" in
    *bandcamp.com)
      kind="bandcamp"
      embed=$(jq -r '.metadata.ogVideo // empty' "$json") ;;
    youtu.be|*youtube.com)
      kind="youtube"
      embed=$(jq -r '.metadata["og:video:url"] // empty' "$json")
      if [ -z "$embed" ]; then
        vid=$(jq -r '.metadata.ogUrl // empty' "$json" | sed -E 's#.*[?&]v=([^&]+).*#\1#; t; s#.*/##')
        [ -n "$vid" ] && embed="https://www.youtube.com/embed/$vid"
      fi ;;
    *soundcloud.com)
      kind="soundcloud"
      track=$(jq -r '.metadata.ogUrl // empty' "$json")
      enc=$(python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=''))" "$track")
      embed="https://w.soundcloud.com/player/?url=${enc}&color=%238b5cf6&auto_play=true&visual=false&hide_related=true&show_comments=false" ;;
  esac
fi

# Download the cover.
curl -sL -A "Mozilla/5.0" "$img" -o "images/cover-$nn.jpg"

# Validate it really is an image.
mime=$(file -b --mime-type "images/cover-$nn.jpg" 2>/dev/null || echo "unknown")
case "$mime" in
  image/*) ;;
  *) rm -f "images/cover-$nn.jpg"
     echo "ERROR: downloaded file was not an image ($mime) for $img" >&2
     exit 6 ;;
esac

jq -n \
  --arg index "$nn" \
  --arg cover "images/cover-$nn.jpg" \
  --arg image_url "$img" \
  --arg ogTitle "$ogtitle" \
  --arg site "$site" \
  --arg url "$url" \
  --arg embed "$embed" \
  --arg embed_kind "$kind" \
  '{index:$index, cover:$cover, image_url:$image_url, ogTitle:$ogTitle, site:$site, url:$url, embed:$embed, embed_kind:$embed_kind}'
