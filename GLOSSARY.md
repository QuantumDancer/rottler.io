# rottler.io

The personal website of Benjamin Rottler: a static site, and the
infrastructure that serves it.

## Language

### Hosts

**Canonical host**:
The one hostname the site is published under, `rottler.io`. Every other
public hostname for the site exists only to send visitors here.
_Avoid_: primary domain, main domain, apex (when the role is meant, not the
DNS position)

**Alternate host**:
A public hostname that answers for the site but is not the canonical host,
today only `www.rottler.io`. It never serves content of its own.
_Avoid_: secondary domain, mirror, alias (the CloudFront term, which also
covers the canonical host)

### Crawlers

**AI crawler**:
An automated client run by an AI vendor that fetches the site's pages on its
own schedule, identified by a vendor-documented user-agent token. Each one is
either a search crawler or a training crawler. Classic search-engine crawlers
(Googlebot, Bingbot) are not AI crawlers.
_Avoid_: AI bot, scraper

**Search crawler**:
An AI crawler that fetches pages so an AI assistant or search product can
cite or link them in its answers. The site welcomes these. Narrower than the
everyday sense of the term: it never means Googlebot or Bingbot.
_Avoid_: AI bot, answer bot

**Training crawler**:
An AI crawler that collects pages as data for training models. The site
opts out of these, so it never becomes model training data.
_Avoid_: AI bot, scraper

**User-initiated fetcher**:
An AI vendor's client that fetches one page because a person asked their
assistant to read it, such as ChatGPT-User or Claude-User. Not a crawler: it
follows no links and keeps no schedule. The site lets these through like any
visitor.
_Avoid_: user agent (the HTTP header, which every client sends), AI crawler
