"""G26 native adapter and M01 text extractor. The service supplies a scoped archive."""
import base64, hashlib, re
from html.parser import HTMLParser
from urllib.parse import unquote
from libzim.search import Searcher, Query

MAX = 8 * 1024 * 1024

class TextExtractor(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style", "head"):
            self.skip += 1
        elif tag in ("p", "div", "br", "li", "h1", "h2", "h3", "tr"):
            self.parts.append("\n")

    def handle_endtag(self, tag):
        if tag in ("script", "style", "head"):
            self.skip = max(0, self.skip - 1)
        elif tag in ("p", "div", "li", "tr"):
            self.parts.append("\n")

    def handle_data(self, data):
        if not self.skip:
            self.parts.append(data)

    def text(self):
        return re.sub(r"\s+", " ", "".join(self.parts)).strip()


def clean_html(html):
    parser = TextExtractor()
    parser.feed(html)
    return parser.text()


clean = clean_html

def sha(b): return hashlib.sha256(b).hexdigest()

class Fault(Exception):
    def __init__(self,code,**data):
        super().__init__(code)
        self.code,self.data=code,data

def safe(path):
    if not isinstance(path,str) or not path: raise Fault('invalid_locator')
    s=path
    for _ in range(4):
        if s.startswith('/') or '\\' in s or any(x in ('.','..') for x in s.split('/')) or re.search(r'[\x00-\x1f]',s):
            raise Fault('invalid_locator')
        if unquote(s)==s: return path
        s=unquote(s)
    raise Fault('invalid_locator')

def window(body,mime,text,form='both',offset=0,max_chars=12000,byte_offset=0,max_bytes=1048576):
    if form not in ('raw','derived','both') or not 1<=max_bytes<=1048576 or not 1<=max_chars<=50000 or min(offset,byte_offset)<0:
        raise Fault('invalid_range')
    out={}
    if form!='derived':
        b=body[byte_offset:byte_offset+max_bytes]
        if byte_offset>len(body): raise Fault('invalid_range')
        out['raw']=dict(base64=base64.b64encode(b).decode(),mime=mime,start=byte_offset,end=byte_offset+len(b),sha256=sha(b),truncated=byte_offset+len(b)<len(body))
    if form!='raw':
        if text is None: raise Fault('text_unavailable')
        if offset>len(text): raise Fault('invalid_range')
        s=text[offset:offset+max_chars]
        end=offset+len(s)
        out['derived']=dict(text=s,start=offset,end=end,truncated=end<len(text),next_offset=end if end<len(text) else None,sha256=sha(s.encode()))
    return out

class Local:
    def __init__(self, opener):
        self.open = opener

    def search(self,c,q,limit,start):
        a=self.open(c)
        if not a.has_fulltext_index: raise Fault('no_fulltext',title_index=bool(a.has_title_index))
        searcher=Searcher(a)
        request=searcher.search(Query().set_query(q))
        return [dict(entry_path=h.path,title=h.title,snippet=clean(h.snippet or '')[:600],rank=n)
                for n,h in enumerate(request.get_results(start,limit),start+1)]
    def title(self,c,q,limit,start):
        from libzim.suggestion import SuggestionSearcher
        archive=self.open(c)
        if not archive.has_title_index: raise Fault('no_title')
        searcher=SuggestionSearcher(archive)
        result=searcher.suggest(q)
        return [dict(entry_path=path,title=archive.get_entry_by_path(path).title,snippet='',rank=n)
                for n,path in enumerate(result.get_results(start,limit),start+1)]
    def read(self,c,path):
        a=self.open(c)
        if not a.has_entry_by_path(path): raise Fault('not_found')
        obj=a.get_entry_by_path(path).get_item()
        if obj.size>MAX: raise Fault('limit_exceeded')
        return bytes(obj.content),obj.mimetype,obj.path
