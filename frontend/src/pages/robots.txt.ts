import type { APIContext } from 'astro';
import { site } from '../data/site';

// robots.txt is advisory: well-behaved crawlers honour it, nothing enforces
// it. There is deliberately no WAF or bot control behind it (it would exceed
// the hosting budget), so this is a statement of policy, not access control.

// The site's content signals (https://contentsignals.org): searchable, usable
// as live input to AI answers, not usable as training data. Defined once and
// repeated in every group that allows crawling, because RFC 9309 makes a
// crawler that matches a named group ignore the `*` group entirely, so each
// named group must be complete on its own.
const contentSignal = 'Content-Signal: search=yes, ai-input=yes, ai-train=no';

// Search crawlers index the site so posts can be cited in AI assistants'
// answers. Allowed explicitly, in a group of their own that carries its own
// Content-Signal line (see above).
const searchCrawlers = ['OAI-SearchBot', 'Claude-SearchBot', 'PerplexityBot'];

// Training crawlers collect content as model training data, which the site
// opts out of. Only vendor-documented tokens are listed; Google-Extended and
// Applebot-Extended are control tokens that leave Google and Apple search
// untouched. Amazonbot is omitted on purpose: it also serves Alexa answers.
// TODO: this list is hand-curated and will go stale as vendors introduce new
// tokens; review it occasionally.
const trainingCrawlers = [
  'GPTBot',
  'ClaudeBot',
  'Google-Extended',
  'Applebot-Extended',
  'CCBot',
  'Meta-ExternalAgent',
  'Bytespider',
  'cohere-training-data-crawler',
];

const group = (agents: string[], rules: string[]) =>
  [...agents.map((agent) => `User-agent: ${agent}`), ...rules].join('\n');

export function GET(context: APIContext) {
  // context.site is derived from `site` in astro.config.mjs, so the Sitemap
  // URL follows SITE_URL like the RSS feed and sitemap do.
  const origin = context.site ?? new URL(site.url);

  const body = [
    // User-initiated fetchers (ChatGPT-User, Claude-User, Perplexity-User) are
    // not named anywhere, so this group lets them through.
    group(['*'], ['Allow: /', contentSignal]),
    group(searchCrawlers, ['Allow: /', contentSignal]),
    // Disallowed entirely, so there is nothing to signal.
    group(trainingCrawlers, ['Disallow: /']),
    `Sitemap: ${new URL('sitemap-index.xml', origin).href}`,
  ].join('\n\n');

  return new Response(`${body}\n`, {
    headers: { 'Content-Type': 'text/plain; charset=utf-8' },
  });
}
