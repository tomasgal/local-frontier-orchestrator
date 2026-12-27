"""Deterministic Wikipedia passage selection shared by KKM and its 0.1.0 adapter."""
from collections import Counter
from html.parser import HTMLParser
import re
from urllib.parse import unquote
from unicodedata import normalize


def key(text):
    return ' '.join(normalize('NFC', text.replace('_', ' ')).casefold().split())


def exact(rows, title):
    matches = [r for r in rows if key(r['title']) == key(title)]
    precise = [r for r in matches if r['title'] == title]
    return (precise or matches)[0] if len(precise or matches) == 1 else None


class Article(HTMLParser):
    def __init__(self):
        super().__init__()
        self.section = 'Lead'
        self.blocks = []
        self.prose = set()
        self.tag = None
        self.skip = 0
        self.box = False
        self.navigation = []

    def handle_starttag(self, tag, attrs):
        if tag == 'table' and not self.skip and not self.box and 'infobox' in (dict(attrs).get('class') or '').split():
            self.box = True
            return
        if tag in ('script', 'style', 'sup', 'nav', 'table', 'figure', 'noscript'):
            self.skip += 1
        if self.skip:
            return
        if (tag == 'tr' if self.box else tag in ('p', 'h2', 'h3', 'h4', 'li', 'blockquote')):
            self.tag, self.words, self.links = tag, [], []
        if self.tag and tag in ('th','td','br','li'):
            self.words.append(' ')
        if tag == 'a':
            target = unquote((dict(attrs).get('href') or '').split('#')[0]).removeprefix('./')
            if re.fullmatch(r'[^:/\\?#\x00-\x1f]{1,100}', target) and not target.startswith('.'):
                title = target.replace('_', ' ')
                if self.tag:
                    self.links.append(title)
                if not self.box:
                    self.navigation.append(title)

    def handle_data(self, data):
        if self.tag and not self.skip:
            self.words.append(data)

    def handle_endtag(self, tag):
        if tag == 'table' and self.box and not self.skip:
            self.box = False
            return
        if tag in ('script', 'style', 'sup', 'nav', 'table', 'figure', 'noscript'):
            self.skip = max(0, self.skip - 1)
        elif not self.skip and self.tag == tag:
            text = ' '.join(''.join(self.words).split())
            self.tag = None
            if tag.startswith('h'):
                self.section = text[:100]
            elif text and key(self.section) not in ('references', 'external links', 'notes', 'bibliography', 'citations',
                                                    'further reading', 'see also', 'sources'):
                self.blocks.append(('Infobox' if self.box else self.section, text, self.links))
                if tag in ('p', 'blockquote') and not self.box:
                    self.prose.add(len(self.blocks))


def terms(text):
    words = re.findall(r'\w+', key(text))
    aliases = {'duties':'duty', 'responsibilities':'duty', 'responsibility':'duty',
               'birthplace':'born','birth':'born','overview':'summary','introduction':'summary',
               'causes':'reason', 'cause':'reason', 'reasons':'reason'}
    return {aliases.get(w, re.sub(r'(?<=\w{4})(?:ing|ed|s)$', '', w)) for w in words
            if len(w) > 2 and w not in ('the','and','for','from','what','who','how','was','did','when','where',
                'through','description','which','with','its','firstly','information','about','written','flowing')}


def passages(raw, need, limit, *, prose_only=False):
    doc = Article()
    doc.feed(raw.decode('utf-8', 'replace'))
    doc.close()
    wanted = terms(need)
    counts = Counter(doc.navigation)
    navigation = sorted(counts, key=lambda s: (-len(terms(s) & wanted), -counts[s]))
    ranked = []
    for index, (section, text, links) in enumerate(doc.blocks, 1):
        if prose_only and (index not in doc.prose or len(text.split()) < 6):
            continue
        if len(text) < 30 or re.match(r'^(?:Book|Chapter|Part|Volume)\s+[IVXLCDM0-9]+:', text):
            continue
        # Keep contiguous text and stable paragraph/character coordinates.
        start = 0
        context = terms(text) & wanted
        while start < len(text):
            end = min(start + 680, len(text))
            if end < len(text):
                cut = text.rfind('. ', start + 210, end)
                end = cut + 1 if cut >= 0 else end
            segment = text[start:end]
            quote = segment.strip()
            offset = start + len(segment) - len(segment.lstrip())
            if len(quote) >= 30:
                matched = terms(quote) & wanted
                score = 3*len(matched) + 4*len(terms(section) & wanted) + len(context)
                if prose_only and section == 'Lead' and matched:
                    score += 6
                if 'born' in wanted and 'born' in matched:
                    score += 9
                # Prefer a matching explanation or enumeration over a lead that only names the topic.
                if matched and ': ' in quote and section not in ('Lead', 'Infobox'):
                    score += 2
                if section == 'Infobox' and len(matched) >= 2:
                    score += 4
                if section == 'Lead' and wanted & {'location','biography','overview','identity','geography',
                                                    'birth','born','death','introduction','summary'}:
                    score += 7
                if section == 'Infobox' and wanted.intersection(terms(quote.partition(':')[0])):
                    score += 4
                targets = sorted(dict.fromkeys(links), key=lambda s: -len(terms(s) & wanted))
                if section != 'Infobox' or matched:
                    ranked.append((score, dict(section=section, paragraph=index, offset=offset,
                                              text=quote, links=list(dict.fromkeys(navigation[:5]+targets[:4])))))
            start = end
    ranked.sort(key=lambda pair: -pair[0])
    chosen, seen = [], set()
    remaining = set(wanted)
    while ranked and len(chosen) < limit:
        score, p = ranked.pop(0)
        if not score and chosen:
            break
        words = terms(p['text'])
        if p['text'] in seen:
            continue
        seen.add(p['text'])
        chosen.append(p)
        remaining -= words
        if wanted and not remaining and (p['section'] != 'Lead' or len(chosen) > 1 or
                                          not ranked or ranked[0][0] < score - 1):
            break
        ranked.sort(key=lambda pair: -(pair[0]+3*len(terms(pair[1]['text']) & remaining)))
    return chosen


def matches_need(need, fragments):
    """Conservative retrieval stopping signal only. Never certifies a claim."""
    wanted = terms(need)
    if not wanted or not fragments:
        return False
    text = ' '.join(p['text'] for p in fragments)
    found = terms(text)
    if re.search(r'\bborn (?:at|in) [A-Z]', text, re.I):
        found.add('place')
    if any(p['section'] == 'Lead' for p in fragments):
        found.add('summary')
    if re.search(r'\b\d{3,4}\b', text):
        found.update(('year', 'date'))
    if any(p['section'] == 'Lead' and re.search(r'\b(?:in|located|situated)\b', p['text']) for p in fragments):
        found.add('location')
    if re.search(r'\b(?:because|owing to|due to|as a result of)\b', text, re.I):
        found.add('reason')
    return wanted <= found
