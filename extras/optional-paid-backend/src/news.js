// News from real publishers only: RSS feeds + (optionally) The Guardian Open Platform.
// Articles link to the original page; we keep only headline, summary, image, publisher, date.
import { cache } from './cache.js';
import { config } from './config.js';

export const FEEDS = [
  { publisher: 'BBC Sport', url: 'https://feeds.bbci.co.uk/sport/football/rss.xml' },
  { publisher: 'The Guardian', url: 'https://www.theguardian.com/football/rss' },
  { publisher: 'Sky Sports', url: 'https://www.skysports.com/rss/12040' },
  { publisher: 'ESPN FC', url: 'https://www.espn.com/espn/rss/soccer/news' },
];

// Headlines with these markers are labelled "Transfer talk / speculation" rather than confirmed.
const SPECULATION = /\b(rumou?rs?|gossip|linked|target(s|ing)?|eye(s|ing)?|consider(s|ing)?|could|set to|in talks|talks|interest(ed)? in|monitor(s|ing)?|keen on|bid for|plot|weigh(s|ing)? up|reportedly|according to reports)\b/i;
const CONFIRMED = /\b(confirm(s|ed)?|sign(s|ed)|announce(s|d)?|completes?|official(ly)?|appoint(s|ed)|agreed? (a )?deal)\b/i;

export function classify(headline, summary = '') {
  const text = `${headline} ${summary}`;
  if (CONFIRMED.test(headline) && !/\?/.test(headline)) return 'report';
  if (SPECULATION.test(text)) return 'speculation';
  return 'report';
}

const decode = (s = '') =>
  s.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/<[^>]+>/g, '')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .trim();

export function parseRSS(xml, publisher) {
  const items = [];
  for (const m of xml.matchAll(/<item\b[\s\S]*?<\/item>/g)) {
    const block = m[0];
    const tag = (name) => block.match(new RegExp(`<${name}[^>]*>([\\s\\S]*?)</${name}>`, 'i'))?.[1];
    const title = decode(tag('title'));
    const link = decode(tag('link') ?? tag('guid'));
    if (!title || !/^https?:/.test(link)) continue;
    const summary = decode(tag('description')).slice(0, 280);
    const image =
      block.match(/<media:(?:thumbnail|content)[^>]*url="([^"]+)"/i)?.[1] ??
      block.match(/<enclosure[^>]*url="([^"]+)"[^>]*type="image/i)?.[1] ?? null;
    const date = tag('pubDate') ?? tag('dc:date');
    items.push({
      id: link,
      headline: title,
      summary,
      image,
      url: link,
      publisher,
      publishedAt: date ? new Date(decode(date)).toISOString() : null,
      kind: classify(title, summary),
    });
  }
  return items;
}

async function fetchFeed(feed) {
  return cache.wrap(`rss:${feed.url}`, config.ttl.news, async () => {
    const res = await fetch(feed.url, { signal: AbortSignal.timeout(8000), headers: { 'user-agent': 'PitchPulse/1.0' } });
    if (!res.ok) throw new Error(`${feed.publisher} HTTP ${res.status}`);
    return parseRSS(await res.text(), feed.publisher);
  });
}

async function guardianSearch(q) {
  if (!config.guardianKey) return [];
  return cache.wrap(`guardian:${q}`, config.ttl.news, async () => {
    const u = new URL('https://content.guardianapis.com/search');
    u.search = new URLSearchParams({ q: `"${q}"`, section: 'football', 'show-fields': 'thumbnail,trailText', 'order-by': 'newest', 'page-size': '15', 'api-key': config.guardianKey });
    const body = await (await fetch(u, { signal: AbortSignal.timeout(8000) })).json();
    return (body.response?.results ?? []).map((r) => ({
      id: r.webUrl, headline: r.webTitle, summary: decode(r.fields?.trailText ?? ''), image: r.fields?.thumbnail ?? null,
      url: r.webUrl, publisher: 'The Guardian', publishedAt: r.webPublicationDate, kind: classify(r.webTitle, r.fields?.trailText),
    }));
  });
}

/**
 * Ranks articles: My Club first, then other followed entities, then general football.
 * `topics` = [{ name, weight }] — names of clubs/players/competitions the user follows.
 */
export function rankNews(articles, topics) {
  const scored = articles.map((a) => {
    const text = `${a.headline} ${a.summary}`.toLowerCase();
    const matched = topics.filter((t) => t.name && text.includes(t.name.toLowerCase()));
    const relevance = matched.reduce((s, t) => s + t.weight, 0);
    return { ...a, matchedTopics: matched.map((t) => t.name), relevance };
  });
  const seen = new Set();
  return scored
    .filter((a) => (seen.has(a.headline) ? false : seen.add(a.headline)))
    .sort((a, b) => b.relevance - a.relevance || (b.publishedAt ?? '').localeCompare(a.publishedAt ?? ''));
}

export async function newsFor(topics) {
  const feeds = await Promise.allSettled(FEEDS.map(fetchFeed));
  const searches = await Promise.allSettled(topics.filter((t) => t.weight >= 2).slice(0, 4).map((t) => guardianSearch(t.name)));
  const all = [...feeds, ...searches].filter((r) => r.status === 'fulfilled').flatMap((r) => r.value);
  return rankNews(all, topics).slice(0, 60);
}
