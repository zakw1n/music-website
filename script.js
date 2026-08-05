// Filter cards by tag + keep the track count fresh.
const grid = document.getElementById('grid');
const chips = document.querySelectorAll('.chip');
const countEl = document.getElementById('count');

function applyFilter(filter) {
  document.querySelectorAll('.card').forEach((card) => {
    const tags = (card.dataset.tags || '').split(' ');
    const show = filter === 'all' || tags.includes(filter);
    card.classList.toggle('is-hidden', !show);
  });
}

chips.forEach((chip) => {
  chip.addEventListener('click', () => {
    chips.forEach((c) => c.classList.remove('is-active'));
    chip.classList.add('is-active');
    applyFilter(chip.dataset.filter);
  });
});

// Show total number of tracks in the footer.
countEl.textContent = grid.querySelectorAll('.card').length;

// --- Click-to-play: swap a cover for its official embedded player (lazy) ---

// Bandcamp / SoundCloud / Spotify: a plain iframe (autoplay handled in the URL).
function buildIframe(kind, src) {
  const iframe = document.createElement('iframe');
  iframe.src = src;
  iframe.loading = 'lazy';
  iframe.allow = 'autoplay; encrypted-media; fullscreen; picture-in-picture';
  iframe.setAttribute('allowfullscreen', '');
  return iframe;
}

// YouTube goes through the IFrame Player API so we can catch "embedding
// disabled" errors (VEVO / "- Topic" art-track uploads) and fall back to a
// "Watch on YouTube" link instead of showing a broken player.
let ytApiPromise = null;
function loadYouTubeApi() {
  if (ytApiPromise) return ytApiPromise;
  ytApiPromise = new Promise((resolve) => {
    if (window.YT && window.YT.Player) return resolve(window.YT);
    const prev = window.onYouTubeIframeAPIReady;
    window.onYouTubeIframeAPIReady = () => {
      if (typeof prev === 'function') prev();
      resolve(window.YT);
    };
    const s = document.createElement('script');
    s.src = 'https://www.youtube.com/iframe_api';
    document.head.appendChild(s);
  });
  return ytApiPromise;
}

function youTubeFallback(player, videoId, coverSrc, title) {
  player.classList.add('is-unavailable');
  const a = document.createElement('a');
  a.className = 'yt-fallback';
  a.href = 'https://www.youtube.com/watch?v=' + videoId;
  a.target = '_blank';
  a.rel = 'noopener';
  const img = document.createElement('img');
  img.className = 'card-cover';
  img.src = coverSrc;
  img.alt = title + ' cover';
  const msg = document.createElement('span');
  msg.className = 'yt-fallback-msg';
  msg.textContent = 'Embedding disabled · Watch on YouTube ↗';
  a.append(img, msg);
  player.replaceChildren(a);
}

function mountYouTube(player, embed, coverSrc, title) {
  const m = embed.match(/embed\/([^?&/]+)/);
  const videoId = m ? m[1] : '';
  const holder = document.createElement('div');
  player.appendChild(holder);
  loadYouTubeApi().then((YT) => {
    new YT.Player(holder, {
      videoId,
      playerVars: { autoplay: 1, rel: 0 },
      events: {
        onReady: (e) => e.target.playVideo(),
        // 100 = removed/private, 101 & 150 = embedding disabled by owner.
        onError: () => youTubeFallback(player, videoId, coverSrc, title),
      },
    });
  });
}

grid.addEventListener('click', (e) => {
  const btn = e.target.closest('.card-play');
  if (!btn) return;
  const { embed, embedKind } = btn.dataset;
  if (!embed) return;

  // Only one player open at a time — revert any other open card to its cover.
  document.querySelectorAll('.card-player').forEach((p) => {
    if (p.previousButton) p.replaceWith(p.previousButton);
  });

  const player = document.createElement('div');
  player.className = 'card-player';
  player.dataset.embedKind = embedKind;
  player.previousButton = btn; // keep the button so we can restore it later

  if (embedKind === 'youtube') {
    const img = btn.querySelector('.card-cover');
    const title = (btn.getAttribute('aria-label') || '').replace(/^Play\s+/, '');
    btn.replaceWith(player);
    mountYouTube(player, embed, img ? img.getAttribute('src') : '', title);
  } else {
    player.appendChild(buildIframe(embedKind, embed));
    btn.replaceWith(player);
  }
});
