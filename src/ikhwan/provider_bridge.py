"""Ikhwan source reader: explicit loopback, database VIEWER, bounded fixed reads."""
import base64, hashlib, json, re, sys, time, unicodedata, urllib.parse, urllib.request

CORPUS_SHA = '8097de7f84e77914e1b01d568f4ae0b917691674274b99c994f26f86ea2c49fc'
WORKB_SHA = '737ba2bf81fc781b81d21605f0ab03e8ce1e730fc1c01c424d0cc08db4489c56'
USER = 'lfo_ikhwan_ro'
ID = re.compile(r'R22-[0-9]{3}-[0-9]{2,3}\Z')
FIELDS = {'commentary': ('title','text_sk','references'), 'term': ('arabic_form','arabic_lemma','slovak_equivalent','explanation_sk','contextual_meanings_sk','uncertainties_sk','references'), 'variant': ('arabic_verified','reported_or_proposed_reading','reading_status','slovak_variant','difference_sk','interpretative_effect_sk','references'), 'audit': ('finding_kind','original_sk_excerpt','proposed_correction_sk','rationale_sk','decision_status','references')}
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs): return None

def require(value):
    if not value: raise ValueError('Invalid source reader contract')

def units(s): return len(s.encode('utf-16-le'))//2

def chunks(text, cap):
    # Exact, contiguous Unicode code point offsets; prefer word boundary.
    start=0
    while start<len(text):
        end=min(len(text),start+cap)
        while units(text[start:end])>cap: end-=1
        if end<len(text):
            boundary=text.rfind(' ',start+cap//2,end)
            if boundary>start: end=boundary+1
        yield start,end,text[start:end]
        start=end

class Reader:
    def __init__(self,endpoint,username,password,timeout_ms):
        u=urllib.parse.urlsplit(endpoint)
        require(u.scheme=='http' and u.hostname=='127.0.0.1' and u.port and u.path in ('','/') and not (u.username or u.password or u.query or u.fragment))
        require(username==USER and isinstance(password,str) and bool(password))
        require(type(timeout_ms) is int and 1<=timeout_ms<=4500)
        self.url=f'http://127.0.0.1:{u.port}/rpc';self.deadline=time.monotonic()+timeout_ms/1000
        self.auth='Basic '+base64.b64encode((username+':'+password).encode()).decode()
        self.opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),NoRedirect())
    def read(self,sql,variables):
        body=json.dumps({'id':1,'method':'query','params':[sql,variables]},ensure_ascii=False).encode()
        req=urllib.request.Request(self.url,data=body,headers={'Authorization':self.auth,'Content-Type':'application/json','Accept':'application/json','Surreal-NS':'research','Surreal-DB':'ikhwan','Surreal-Auth-NS':'research','Surreal-Auth-DB':'ikhwan'})
        left=self.deadline-time.monotonic()
        if left<=0: raise TimeoutError()
        with self.opener.open(req,timeout=left) as resp: raw=resp.read(524289)
        if time.monotonic()>=self.deadline: raise TimeoutError()
        require(len(raw)<=524288)
        d=json.loads(raw);require(d.get('id')==1 and 'error' not in d and len(d['result'])==1 and d['result'][0]['status']=='OK')
        rows=d['result'][0]['result'];require(isinstance(rows,list) and all(isinstance(r,dict) for r in rows));return rows
    def marker(self):
        rows=self.read('SELECT payload FROM metadata WHERE source_id = $id LIMIT 2;',{'id':'workb_manifest'})
        require(len(rows)==1 and rows[0]['payload']['value']['source_provenance']['korpus.jsonl']['sha256']==CORPUS_SHA)
    def target(self,sid):
        rows=self.read('SELECT source_id, ordinal, payload FROM segment WHERE source_id = $sid LIMIT 2;',{'sid':sid})
        require(len(rows)<=1)
        return rows[0] if rows else None

def hit(project, sid, locator, text, attribution, revision, scope):
    require(isinstance(text,str) and text.strip() and units(text)<=1024)
    return {'project_id':project,'corpus':'ikhwan','text':text,'attribution':attribution,'source_id':sid,'locator':locator,'revision':revision,'scope':scope,'polarity':'UNSPECIFIED','modality':'UNSPECIFIED'}

def passage_hits(rows,lang,project,cap):
    for r in rows:
        p=r['payload'];sid=r['source_id'];require(ID.fullmatch(sid) and p['id']==sid)
        for language in ('ar','sk') if lang=='both' else (lang,):
            text=p[language]; require(isinstance(text,str))
            label='Arabic working source, Hindawi H2018-II' if language=='ar' else 'Slovak working translation, Work A (not independently certified)'
            for start,end,chunk in chunks(text,cap):
                if chunk.strip(): yield hit(project,sid,f'{sid}:{language}:cp{start}-{end}',chunk,label,CORPUS_SHA,sid)

SCHOLARSHIP_SOURCES = ('callatay2022','mattila2025','gm2009','griffel2025','adamsonsomma2024')

def scholarship_hit(row,req,start,end):
    p=row['payload'];sid=row['source_id'];doc=p['document_id'];n=p['pdf_page'];text=p['text'];revision=p['pdf_sha256']
    require(doc in SCHOLARSHIP_SOURCES and type(n) is int and n>0 and sid==p['id']==f'{doc}:p{n:03d}' and re.fullmatch(r'[0-9a-f]{64}',revision) and p['status']=='TEXT')
    label=f"{p['author']} ({p['year']}), {p['kind']}; scholarly source or reference translation with notes, not Arabic primary text"
    locator=f"{doc}:pdf{n}:printed{p['printed_page']}:cp{start}-{end}"
    return hit(req['project'],sid,locator,text[start:end],label,revision,doc)

def scholarship_read(r,req):
    a=req['arguments'];op=req['operation'];source=a['source'];limit=a['limit'];offset=a['offset'];cap=req['max_chars']
    if op in ('READ_SCHOLARSHIP','READ_SCHOLARSHIP_PRINTED'):
        printed=op=='READ_SCHOLARSHIP_PRINTED'
        field='printed_page' if printed else 'pdf_page'
        page=str(a['printed_page']) if printed else a['page']
        rows=r.read(f'SELECT source_id, payload FROM scholarship_page WHERE payload.document_id = $source AND payload.{field} = $page LIMIT 2;',{'source':source,'page':page})
        require(len(rows)<=1)
        if not rows or rows[0]['payload']['status']!='TEXT':return {'Status':'OK','Hits':[]}
        p=rows[0]['payload'];require(p['document_id']==source and p[field]==page);hits=[scholarship_hit(rows[0],req,start,end) for start,end,t in chunks(p['text'],cap) if t.strip()]
        return {'Status':'PARTIAL' if len(hits)>offset+limit else 'OK','Hits':hits[offset:offset+limit]}
    q=' '.join(a['query'].split());mapped=bool(ID.fullmatch(q));predicate='$q IN segment_ids' if mapped else 'string::contains(payload.search_text, $q)'
    rows=r.read(f"SELECT source_id, segment_ids, payload FROM scholarship_page WHERE payload.status = 'TEXT' AND ($source = 'all' OR payload.document_id = $source) AND ({predicate}) ORDER BY ordinal LIMIT {limit+1} START {offset};",{'source':source,'q':q if mapped else q.lower()})
    hits=[];partial=len(rows)>limit
    for row in rows[:limit]:
        p=row['payload'];text=p['text'];require(source=='all' or p['document_id']==source)
        if mapped:
            require(q in row['segment_ids'] and q in p['segment_ids']);pos=0
        else:
            match=re.search(r'\s+'.join(re.escape(x) for x in q.split()),text,re.IGNORECASE)
            if not match:partial=True;continue
            pos=match.start()
        start=max(0,pos-cap//3);end=min(len(text),start+cap)
        while units(text[start:end])>cap:end-=1
        hits.append(scholarship_hit(row,req,start,end))
    return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}


def rasail_normalize(text):
    return ''.join(c for c in unicodedata.normalize('NFKC',text) if unicodedata.category(c)!='Mn' and c!='ـ').translate(str.maketrans('أإآٱى','ااااي'))

def rasail_hit(row,req,start,end):
    p=row['payload'];sid=row['source_id'];ep=p['epistle'];b=p['block'];revision=p['epub_sha256']
    require(type(ep) is int and 1<=ep<=52 and type(b) is int and b>0 and sid==p['id']==f'RA-H2018-E{ep:02d}-B{b:04d}' and re.fullmatch(r'[0-9a-f]{64}',revision))
    label=f'Hindawi 2018 Arabic Rasail, vol {p["volume"]}, epistle {ep}, {p["kind"]}, {p["role"]}; source transcription, not critical edition'
    locator=f'{sid}:{p["section"] or "root"}:cp{start}-{end}'
    return hit(req['project'],sid,locator,p['text'][start:end],label,revision,f'RA-H2018-E{ep:02d}')

def rasail_read(r,req):
    a=req['arguments'];ep=a['epistle'];limit=a['limit'];offset=a['offset'];cap=req['max_chars']
    if req['operation']=='READ_RASAIL':
        rows=r.read('SELECT source_id, payload FROM rasail_block WHERE payload.epistle = $ep AND payload.block = $block LIMIT 2;',{'ep':ep,'block':a['block']});require(len(rows)<=1)
        if not rows:return {'Status':'OK','Hits':[]}
        p=rows[0]['payload'];require(p['epistle']==ep and p['block']==a['block']);hits=[rasail_hit(rows[0],req,start,end) for start,end,t in chunks(p['text'],cap) if t.strip()]
        return {'Status':'PARTIAL' if len(hits)>offset+limit else 'OK','Hits':hits[offset:offset+limit]}
    q=rasail_normalize(' '.join(a['query'].split()));require(bool(q))
    rows=r.read(f'SELECT source_id, payload FROM rasail_block WHERE ($ep = 0 OR payload.epistle = $ep) AND string::contains(payload.search_text, $q) ORDER BY ordinal LIMIT {limit+1} START {offset};',{'ep':ep,'q':q})
    hits=[];partial=len(rows)>limit
    for row in rows[:limit]:
        p=row['payload'];text=p['text'];require(ep==0 or p['epistle']==ep);require(q in rasail_normalize(text))
        # Recover an exact source position, including removed diacritics. Rare normalization compositions may require reading the complete block.
        normalized='';positions=[]
        for i,c in enumerate(text):
            v=rasail_normalize(c);normalized+=v;positions.extend([i]*len(v))
        pos=normalized.find(q)
        if pos<0:partial=True;continue
        start=max(0,positions[pos]-cap//4);end=min(len(text),start+cap)
        while units(text[start:end])>cap:end-=1
        if positions[pos+len(q)-1]>=end:partial=True
        hits.append(rasail_hit(row,req,start,end))
    return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}

# Fixed grammar, no free-form queries or nested plans. Source roles are uniform.
SELECTOR = re.compile(r'(?:segment:(R22-[0-9]{3}-[0-9]{2,3}):(ar|sk|both)|rasail:([1-9][0-9]?):([1-9][0-9]{0,4})|scholar:([a-z0-9]+):(pdf|printed):([1-9][0-9]{0,4})):(all|0|[1-9][0-9]{0,3})\Z')
SLOTS = ('first','second','third','fourth')

def parse_selector(value):
    require(isinstance(value,str) and len(value)<=100)
    m=SELECTOR.fullmatch(value); require(m)
    sid,lang,ep,block,source,mode,page,chunk=m.groups()
    offset=0 if chunk=='all' else int(chunk)
    require(offset<=1000)
    limit=8 if chunk=='all' else 1
    if sid: op='READ_PASSAGE'; args=dict(segment=sid,language=lang,before=0,after=0,offset=offset,limit=limit)
    elif ep:
        require(1<=int(ep)<=52 and 1<=int(block)<=10000)
        op='READ_RASAIL';args=dict(epistle=int(ep),block=int(block),offset=offset,limit=limit)
    else:
        require(source in SCHOLARSHIP_SOURCES and 1<=int(page)<=10000)
        op='READ_SCHOLARSHIP_PRINTED' if mode=='printed' else 'READ_SCHOLARSHIP'
        args=dict(source=source,offset=offset,limit=limit);args['printed_page' if mode=='printed' else 'page']=int(page)
    return op,args,chunk=='all'

def comparison_read(r,req):
    a=req['arguments'];groups=[];partial=False
    for slot in SLOTS:
        if a[slot]=='none':continue
        op,args,all_chunks=parse_selector(a[slot])
        sub=dict(req,operation=op,arguments=args)
        # Reuse the same reader and deadline, never a new service or model call.
        if op=='READ_PASSAGE':
            target=r.target(args['segment'])
            if target is None:res={'Status':'OK','Hits':[]}
            else:
                rows=[target]; require(target['source_id']==args['segment'])
                hits=list(passage_hits(rows,args['language'],req['project'],req['max_chars']))
                start=args['offset'];end=start+args['limit']
                res={'Status':'PARTIAL' if len(hits)>end else 'OK','Hits':hits[start:end]}
        elif op=='READ_RASAIL':res=rasail_read(r,sub)
        else:res=scholarship_read(r,sub)
        # For an explicit chunk, later chunks were not requested. Missing requested
        # evidence and truncated all-chunk reads are disclosed as PARTIAL.
        if not res['Hits'] or (all_chunks and res['Status']!='OK'):partial=True
        groups.append(res['Hits'])
    # First evidence from every requested source, then additional chunks in order.
    # Deduplicate identical locators/revisions without fabricating joined records.
    result=[];seen=set()
    for i in range(max(map(len,groups),default=0)):
        for group in groups:
            if i>=len(group):continue
            h=group[i];key=(h['source_id'],h['locator'],h['revision'])
            if key in seen:continue
            seen.add(key)
            if len(result)<a['limit']:result.append(h)
            else:partial=True
    return {'Status':'PARTIAL' if partial else 'OK','Hits':result}

GRAPH_ID = re.compile(r'[a-z][a-z0-9_]{0,63}\Z')
GRAPH_CLAIMS = ('PROPOSITION','INTERPRETATION','QUESTION')

def graph_read(r,req):
    a=req['arguments']; topic=a['topic']; limit=a['limit']; offset=a['offset']; cap=req['max_chars']
    if topic=='all':
        rows=r.read(f"SELECT source_id, payload FROM ikhwan_kg_node WHERE payload.kind IN ['PROPOSITION','INTERPRETATION','QUESTION'] ORDER BY ordinal LIMIT {limit+1} START {offset};",{})
    else:
        links=r.read(f"SELECT payload FROM ikhwan_kg_edge WHERE payload.predicate = 'ABOUT' AND payload.to_id = $topic ORDER BY ordinal LIMIT {limit+1} START {offset};",{'topic':topic})
        ids=[x['payload']['from_id'] for x in links];require(len(ids)==len(set(ids)) and all(GRAPH_ID.fullmatch(x) for x in ids))
        if not ids:return {'Status':'OK','Hits':[]}
        require(all(x['payload']['predicate']=='ABOUT' and x['payload']['to_id']==topic for x in links))
        byid={x['source_id']:x for x in r.read('SELECT source_id, payload FROM ikhwan_kg_node WHERE source_id IN $ids LIMIT 9;',{'ids':ids})}
        require(set(byid)==set(ids));rows=[byid[x] for x in ids]
    partial=len(rows)>limit;rows=rows[:limit]
    if not rows:return {'Status':'OK','Hits':[]}
    ids=[x['source_id'] for x in rows];require(len(ids)==len(set(ids)) and all(GRAPH_ID.fullmatch(x) for x in ids))
    links=r.read("SELECT payload FROM ikhwan_kg_edge WHERE payload.predicate = 'GROUNDED_IN' AND payload.from_id IN $ids ORDER BY ordinal LIMIT 65;",{'ids':ids})
    require(len(links)<=64)
    anchors=sorted({x['payload']['to_id'] for x in links});require(anchors and all(GRAPH_ID.fullmatch(x) for x in anchors))
    sources={x['source_id']:x['payload'] for x in r.read('SELECT source_id, payload FROM ikhwan_kg_node WHERE source_id IN $ids LIMIT 64;',{'ids':anchors})}
    require(set(sources)==set(anchors) and all(x['kind']=='SOURCE_ANCHOR' and x['id']==key for key,x in sources.items()))
    hits=[]
    for row in rows:
        p=row['payload'];sid=row['source_id'];require(p['id']==sid and p['kind'] in GRAPH_CLAIMS and p['status']=='PROPOSED')
        own=[x['payload'] for x in links if x['payload']['from_id']==sid];require(own and all(x['predicate']=='GROUNDED_IN' for x in own))
        refs=[sources[x['to_id']]['locator'] for x in own]
        text=f"{p['label']} [{sid}; {p['kind']}; {p['status']}; {p['basis']}; {p.get('modality','UNSPECIFIED')}]\nAtribucia: {p['attribution']}\n{p['text']}\nZdrojove lokatory (odkazy, nie samotne primarne doklady): "+'; '.join(refs)
        revision=hashlib.sha256(json.dumps([p,own,[sources[x['to_id']] for x in own]],ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()).hexdigest()
        start,end,chunk=next(chunks(text,cap))
        if end<len(text):partial=True
        hits.append(hit(req['project'],sid,f'graph:{sid}:cp{start}-{end}',chunk,'AI-assisted G22 draft graph; proposed, not human approved or primary evidence',revision,'ikhwan_graph'))
    return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}

# M07.4: explicit bounded graph operations. Graph metadata is MODEL_CLAIM;
# source dereferencing is a separate SOURCE_EVIDENCE operation.
GRAPH_KINDS = ('CONCEPT','TEXT_VARIANT','SOURCE_ANCHOR') + GRAPH_CLAIMS
GRAPH_PREDICATES = ('ABOUT','GROUNDED_IN','ALTERNATIVE_READING_AT_E22','TEXTUAL_PARALLEL','QUALIFIES','ELABORATES')
HEX = re.compile(r'[0-9a-f]{64}\Z')
def digest(text): return hashlib.sha256(text.encode('utf-8')).hexdigest()
def canonical(p): return json.dumps(p,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False)

def graph_nodes(r,ids):
    require(len(ids)<=128 and all(GRAPH_ID.fullmatch(x) for x in ids))
    if not ids:return {}
    rows=r.read('SELECT source_id, payload FROM ikhwan_kg_node WHERE source_id IN $ids ORDER BY source_id LIMIT 129;',{'ids':sorted(set(ids))})
    nodes={x['source_id']:x['payload'] for x in rows}
    require(len(rows)==len(nodes) and set(nodes)==set(ids) and all(p['id']==k and p['kind'] in GRAPH_KINDS for k,p in nodes.items()))
    return nodes

def graph_exact(r,sid):
    rows=r.read('SELECT source_id, payload FROM ikhwan_kg_node WHERE source_id = $sid LIMIT 2;',{'sid':sid})
    require(len(rows)<=1)
    if not rows:return None
    p=rows[0]['payload'];require(rows[0]['source_id']==sid==p['id'] and p['kind'] in GRAPH_KINDS)
    return p

def walk_graph(r,root,direction,predicate,depth,source_mode=False):
    # Frontier selection is deterministic; each layer is one fixed database query.
    # Edge endpoints are canonical in/out records as checked by original importer.
    # Source mode does not expand through unrelated topics from a claim.
    seen={root};front=[root];edges=[];edge_ids=set();partial=False
    for level in range(1,depth+1):
        if not front:break
        condition={'out':'payload.from_id IN $ids','in':'payload.to_id IN $ids','both':'(payload.from_id IN $ids OR payload.to_id IN $ids)'}[direction]
        if source_mode:
            condition='('+condition+') AND (payload.predicate != \'ABOUT\' OR payload.to_id = $root)'
        rows=r.read(f'SELECT source_id, payload FROM ikhwan_kg_edge WHERE ({condition}) AND ($pred = \'all\' OR payload.predicate = $pred) ORDER BY ordinal, source_id LIMIT 65;',{'ids':front,'pred':predicate,'root':root})
        partial |= len(rows)>64;next_front=[]
        for row in rows[:64]:
            p=row['payload'];eid=row['source_id'];a,b=p['from_id'],p['to_id'];pred=p['predicate']
            require(eid==p['id'] and all(GRAPH_ID.fullmatch(x) for x in (eid,a,b)) and pred in GRAPH_PREDICATES and (predicate=='all' or predicate==pred))
            require((direction in ('out','both') and a in front) or (direction in ('in','both') and b in front))
            if eid in edge_ids:continue
            if len(edges)>=64:partial=True;break
            edge_ids.add(eid);edges.append((level,p))
            for n in (a,b):
                if n not in seen:
                    seen.add(n)
                    # Do not expand from a source anchor into other claims.
                    if not (source_mode and pred=='GROUNDED_IN' and n==b):next_front.append(n)
        front=next_front
    return edges,partial

def graph_node_hit(req,p,prefix='',identity=None,extra=None):
    sid=p['id'];kind=p['kind'];require(kind in GRAPH_KINDS)
    if kind in GRAPH_CLAIMS:
        require(isinstance(p['text'],str) and isinstance(p['attribution'],str) and isinstance(p['status'],str))
        body=f"{p['label']} [{sid}; {kind}; {p['status']}; {p['basis']}; {p.get('modality','UNSPECIFIED')}]\nAttribution: {p['attribution']}\n{p['text']}"
    else:
        body=f"{p['label']} [{sid}; {kind}]\n"+canonical({k:v for k,v in p.items() if k not in ('label','id','kind')})
    text=prefix+body
    a,b,t=next(chunks(text,req['max_chars']));rev=digest(canonical([p,extra]))
    return hit(req['project'],identity or sid,f'graph:{identity or sid}:cp{a}-{b}',t,'AI-assisted G22 graph record; not independent verification or source text',rev,'ikhwan_graph'),b<len(text)

def anchor_hits(r,req,p,source_row=None):
    table=p['table'];field=p['field'];sid=p['source_id'];lo=p['cp_start'];hi=p['cp_end']
    require(p['kind']=='SOURCE_ANCHOR' and table in ('segment','rasail_block','scholarship_page') and field in (('ar','sk') if table=='segment' else ('text',)))
    require(type(lo) is int and type(hi) is int and 0<=lo<hi and HEX.fullmatch(p['revision']) and HEX.fullmatch(p['excerpt_sha256']))
    if source_row is None:
        if table=='scholarship_page':
            # M05 import uses a deterministic hashed record ID. Bypass RPC
            # coercion of colon-bearing scholarly source identifiers.
            require(isinstance(sid,str) and bool(sid))
            rid='r_'+digest(sid)[:32]
            rows=r.read(f'SELECT source_id, payload FROM {table}:{rid};',{})
        else:
            rows=r.read(f'SELECT source_id, payload FROM {table} WHERE source_id = $sid LIMIT 2;',{'sid':sid})
        require(len(rows)==1);source_row=rows[0]
    q=source_row['payload'];require(source_row['source_id']==sid==q['id'])
    text=q[field];revision=CORPUS_SHA if table=='segment' else q['epub_sha256'] if table=='rasail_block' else q['pdf_sha256']
    require(revision==p['revision'] and isinstance(text,str) and hi<=len(text) and digest(text[lo:hi])==p['excerpt_sha256'])
    results=[]
    for a,b,t in chunks(text[lo:hi],req['max_chars']):
        if not t.strip():continue
        a+=lo;b+=lo
        if table=='segment':
            label='Arabic working source, Hindawi H2018-II' if field=='ar' else 'Slovak working translation, Work A (not independently certified)'
            h=hit(req['project'],sid,f'{sid}:{field}:cp{a}-{b}',t,label,revision,sid)
        elif table=='rasail_block':h=rasail_hit(source_row,req,a,b)
        else:h=scholarship_hit(source_row,req,a,b)
        results.append(h)
    return results

def graph_extended_read(r,req):
    a=req['arguments'];op=req['operation'];root=a['node'];limit=a['limit'];offset=a['offset'];p=graph_exact(r,root)
    if p is None:return {'Status':'OK','Hits':[]}
    if op=='READ_GRAPH_NODE':
        if offset:return {'Status':'OK','Hits':[]}
        h,trunc=graph_node_hit(req,p);return {'Status':'PARTIAL' if trunc else 'OK','Hits':[h]}
    sources=op=='READ_GRAPH_SOURCES'
    if sources and p['kind']=='SOURCE_ANCHOR':
        hits=anchor_hits(r,req,p);return {'Status':'PARTIAL' if len(hits)>offset+limit else 'OK','Hits':hits[offset:offset+limit]}
    edges,partial=walk_graph(r,root,'both' if sources else a['direction'],'all' if sources else a['predicate'],a['depth'],sources)
    if sources:
        ids=([root] if p['kind']=='SOURCE_ANCHOR' else [])+list(dict.fromkeys(e['to_id'] for _,e in edges if e['predicate']=='GROUNDED_IN'))
        # Only actual source anchors; no fabricated quotation. Limit materialization
        # to requested anchor page, then interleave chunks across anchors.
        nodes=graph_nodes(r,ids[offset:offset+limit]);groups=[]
        partial |= len(ids)>offset+limit
        for i in ids[offset:offset+limit]:groups.append(anchor_hits(r,req,nodes[i]))
        hits=[];seen=set()
        for n in range(max(map(len,groups),default=0)):
            for group in groups:
                if n>=len(group):continue
                h=group[n];k=(h['source_id'],h['locator'],h['revision'])
                if k in seen:continue
                seen.add(k)
                if len(hits)<limit:hits.append(h)
                else:partial=True
        return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}
    page=edges[offset:offset+limit];partial |= len(edges)>offset+limit
    ids=list(dict.fromkeys(n for _,e in page for n in (e['from_id'],e['to_id'])))
    nodes=graph_nodes(r,ids);hits=[]
    for level,e in page:
        x,y=nodes[e['from_id']],nodes[e['to_id']]
        # Always include edge and both endpoints; prioritize claim over concept.
        target=x if x['kind'] in GRAPH_CLAIMS and y['kind'] not in GRAPH_CLAIMS else y if e['to_id']!=root else x
        prefix=f"Edge {e['id']} (depth {level}): {x['id']} --{e['predicate']}--> {y['id']}\n"
        h,trunc=graph_node_hit(req,target,prefix,e['id'],[e,x,y]);hits.append(h);partial |= trunc
    return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}

# M07.4: separately built, local-only derived search index.
import math
INDEX_TABLE='ikhwan_retrieval_v1'
INDEX_MANIFEST='ikhwan_retrieval_manifest_v1'
INDEX_SCHEMA='g22-retrieval-v1'
EMBED_MODEL='qwen3-embedding:0.6b'

def normalize_search(text):
    # Separate retrieval representation; never used as quoted evidence.
    folded=unicodedata.normalize('NFKD',rasail_normalize(text)).casefold()
    return ' '.join(''.join(c for c in folded if unicodedata.category(c)!='Mn').split())

def search_terms(q):
    terms=list(dict.fromkeys(re.findall(r'[^\W_]+',normalize_search(q),flags=re.UNICODE)))
    require(1<=len(terms)<=16 and all(len(x)<=128 for x in terms))
    return terms

def local_ollama(port,path,body=None,timeout=4.0):
    require(type(port) is int and 1<=port<=65535 and path in ('/api/tags','/api/embed'))
    data=None if body is None else canonical(body).encode('utf-8')
    req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,data=data,headers={'Content-Type':'application/json','Accept':'application/json'})
    opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),NoRedirect())
    if timeout<=0:raise TimeoutError()
    with opener.open(req,timeout=timeout) as response:raw=response.read(8388609)
    require(len(raw)<=8388608)
    return json.loads(raw)

def model_digest(port,timeout):
    models=local_ollama(port,'/api/tags',timeout=timeout)['models']
    rows=[m for m in models if m.get('name')==EMBED_MODEL or m.get('model')==EMBED_MODEL]
    require(len(rows)==1);d=rows[0]['digest'].removeprefix('sha256:');require(HEX.fullmatch(d));return d

def embed_texts(port,items,timeout):
    result=local_ollama(port,'/api/embed',{'model':EMBED_MODEL,'input':items,'truncate':False,'keep_alive':'15m'},timeout)
    vectors=result['embeddings'];require(len(vectors)==len(items) and len(vectors)>0)
    dim=len(vectors[0]);require(16<=dim<=4096)
    require(all(len(v)==dim and all(type(x) in (float,int) and math.isfinite(x) for x in v) and any(x!=0 for x in v) for v in vectors))
    return vectors

def index_item(table,row,field,start,end,text,revision,lang):
    p=row['payload'];sid=row['source_id'];require(p['id']==sid)
    meta={'table':table,'source_id':sid,'field':field,'cp_start':start,'cp_end':end,'revision':revision,'excerpt_sha256':digest(text),'language':lang}
    # The identifier pins the source span, not the contents; changes replace only derived data.
    key='r_'+digest(canonical([table,sid,field,start,end]))[:32]
    return key,meta,text

def index_items(table,row):
    p=row['payload'];sid=row['source_id'];require(p['id']==sid)
    if table=='ikhwan_kg_node':
        if p['kind']=='SOURCE_ANCHOR':return
        require(p['kind'] in GRAPH_KINDS)
        text='\n'.join(str(p[k]) for k in ('label','arabic','text','attribution') if p.get(k))
        if not text.strip():return
        yield index_item(table,row,'graph',0,len(text),text,digest(canonical(p)),'graph');return
    if table=='segment':fields=[('ar','ar'),('sk','sk')];revision=CORPUS_SHA
    elif table=='scholarship_page':
        if p['status']!='TEXT':return
        fields=[('text','scholarship')];revision=p['pdf_sha256']
    elif table=='rasail_block':fields=[('text','rasail')];revision=p['epub_sha256']
    else:raise ValueError('Unknown index table')
    require(HEX.fullmatch(revision))
    for field,lang in fields:
        text=p[field];require(isinstance(text,str))
        for start,end,t in chunks(text,768):
            if t.strip():yield index_item(table,row,field,start,end,t,revision,lang)

def index_manifest(r):
    rows=r.read(f"SELECT payload FROM {INDEX_MANIFEST} WHERE source_id = 'active' LIMIT 2;",{})
    require(len(rows)==1);m=rows[0]['payload']
    require(m['schema']==INDEX_SCHEMA and m['state']=='READY' and m['model']==EMBED_MODEL and HEX.fullmatch(m['model_digest']) and HEX.fullmatch(m['generation']) and type(m['dimensions']) is int and 16<=m['dimensions']<=4096 and type(m['port']) is int and 1<=m['port']<=65535)
    return m

def rrf(lex,vec):
    # Reciprocal rank fusion, deterministic tie break on the stable index ID.
    scores={};rows={}
    for group in (lex,vec):
        for i,row in enumerate(group,1):
            key=row['source_id'];require(isinstance(key,str));scores[key]=scores.get(key,0)+1/(60+i);rows[key]=row
    return [rows[k] for k in sorted(scores,key=lambda k:(-scores[k],k))]

def search_index(r,req):
    a=req['arguments'];graph=req['operation']=='SEARCH_GRAPH';m=index_manifest(r);mode=a['mode'];limit=a['limit'];offset=a['offset'];scope='graph' if graph else a['scope'];terms=search_terms(a['query'])
    require(scope!='rasail' or m.get('include_rasail') is True)
    # Cap candidate window and reject pagination outside it. Exact cosine (no ANN).
    top=64;vars={'gen':m['generation'],'scope':scope}
    pred="generation = $gen AND (language = $scope OR ($scope = 'all' AND language != 'graph'))"
    cols='source_id, payload, language'
    lex=[];vec=[]
    if mode in ('lexical','hybrid'):
        conds=[];scores=[]
        for i,t in enumerate(terms):
            var=f't{i}';vars[var]=t;cond=f'string::contains(search_text, ${var})';conds.append(cond);scores.append(f'(IF {cond} THEN 1 ELSE 0 END)')
        vars['phrase']=normalize_search(a['query']);scores.append('(IF string::contains(search_text, $phrase) THEN 2 ELSE 0 END)')
        score=' + '.join(scores);where=' OR '.join(conds)
        lex=r.read(f'SELECT {cols}, ({score}) AS score FROM {INDEX_TABLE} WHERE {pred} AND ({where}) ORDER BY score DESC, source_id ASC LIMIT {top};',vars)
    if mode in ('vector','hybrid'):
        remaining=lambda:r.deadline-time.monotonic()
        require(model_digest(m['port'],remaining())==m['model_digest'])
        v=embed_texts(m['port'],[a['query']],remaining())[0];require(len(v)==m['dimensions'])
        vec=r.read(f'SELECT {cols}, vector::similarity::cosine(vector, $vec) AS score FROM {INDEX_TABLE} WHERE {pred} ORDER BY score DESC, source_id ASC LIMIT {top};',dict(vars,vec=v))
    rows=rrf(lex,vec) if mode=='hybrid' else lex if mode=='lexical' else vec
    partial=len(rows)>offset+limit or len(lex)==top or len(vec)==top;hits=[];seen=set()
    for row in rows[offset:offset+limit]:
        p=row['payload'];table=p['table'];sid=p['source_id'];lang=row['language']
        require(lang==p['language'] and (scope=='all' and lang!='graph' or scope==lang))
        if graph:
            require(table=='ikhwan_kg_node' and GRAPH_ID.fullmatch(sid));node=graph_exact(r,sid);require(node is not None and digest(canonical(node))==p['revision'])
            h,trunc=graph_node_hit(req,node);partial |= trunc
            # Enrich ranked graph results with a bounded typed neighborhood, preserving
            # model-claim status. Source evidence is a separate operation by contract.
            if a['enrich']:
                edges,cut=walk_graph(r,sid,'both','all',1);partial |= cut
                links='; '.join(f"{e['from_id']} {e['predicate']} {e['to_id']}" for _,e in edges[:8]);partial |= len(edges)>8
                if links:
                    h,trunc=graph_node_hit(req,node,'Relations: '+links+'\n',extra=[e for _,e in edges[:8]]);partial |= trunc
            if sid not in seen:hits.append(h);seen.add(sid)
        else:
            require(table in ('segment','scholarship_page','rasail_block'))
            # Reread exact canonical source and verify span revision/hash; the search
            # score or normalized index text never becomes SOURCE_EVIDENCE.
            anchor=dict(p,kind='SOURCE_ANCHOR');hs=anchor_hits(r,req,anchor)
            if len(hs)!=1:partial=True
            for h in hs:
                key=(h['source_id'],h['locator'],h['revision'])
                if key in seen:continue
                if len(hits)>=limit:partial=True;break
                hits.append(h);seen.add(key)
    return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}

def execute(req, reader_factory=Reader):
    require(req['corpus']=='ikhwan' and isinstance(req['project'],str) and re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,63}',req['project']) and req['fingerprint']==CORPUS_SHA)
    a=req['arguments'];op=req['operation'];limit=a['limit'];cap=req['max_chars'];offset=a.get('offset',0)
    require(type(limit) is int and 1<=limit<=8 and type(cap) is int and 128<=cap<=1024 and type(offset) is int and 0<=offset<=1000)
    if op=='READ_GRAPH':
        require(set(a)=={'topic','offset','limit'} and isinstance(a['topic'],str) and GRAPH_ID.fullmatch(a['topic']))
    elif op in ('SEARCH_SOURCES','SEARCH_GRAPH'):
        require(set(a)=={'query','mode','offset','limit',('enrich' if op=='SEARCH_GRAPH' else 'scope')} and isinstance(a['query'],str) and 1<=len(a['query'].strip())<=128 and a['mode'] in ('lexical','vector','hybrid') and offset+limit<=64)
        search_terms(a['query'])
        if op=='SEARCH_GRAPH':require(type(a['enrich']) is bool)
        else:require(a['scope'] in ('all','ar','sk','scholarship','rasail'))
    elif op in ('READ_GRAPH_NODE','READ_GRAPH_RELATIONS','READ_GRAPH_SOURCES'):
        keys={'node','offset','limit'} | ({'depth'} if op!='READ_GRAPH_NODE' else set()) | ({'direction','predicate'} if op=='READ_GRAPH_RELATIONS' else set())
        require(set(a)==keys and isinstance(a['node'],str) and GRAPH_ID.fullmatch(a['node']))
        if op!='READ_GRAPH_NODE':require(type(a['depth']) is int and 1<=a['depth']<=2)
        if op=='READ_GRAPH_RELATIONS':require(a['direction'] in ('in','out','both') and a['predicate'] in ('all',)+GRAPH_PREDICATES)
    elif op=='READ_PASSAGE':
        require(set(a)=={'segment','language','before','after','offset','limit'} and ID.fullmatch(a['segment']) and a['language'] in ('ar','sk','both') and all(type(a[k]) is int and 0<=a[k]<=4 for k in ('before','after')))
    elif op=='FIND_PASSAGES':
        require(set(a)=={'query','language','offset','limit'} and isinstance(a['query'],str) and 1<=len(a['query'].strip())<=128 and a['language'] in ('ar','sk','both'))
    elif op=='READ_EDITORIAL':
        require(set(a)=={'segment','layer','offset','limit'} and ID.fullmatch(a['segment']) and a['layer'] in FIELDS)
    elif op=='FIND_SCHOLARSHIP':
        require(set(a)=={'query','source','offset','limit'} and a['source'] in ('all',)+SCHOLARSHIP_SOURCES and isinstance(a['query'],str) and 1<=len(a['query'].strip())<=128)
    elif op=='READ_SCHOLARSHIP':
        require(set(a)=={'source','page','offset','limit'} and a['source'] in SCHOLARSHIP_SOURCES and type(a['page']) is int and 1<=a['page']<=10000)
    elif op=='READ_SCHOLARSHIP_PRINTED':
        require(set(a)=={'source','printed_page','offset','limit'} and a['source'] in SCHOLARSHIP_SOURCES and type(a['printed_page']) is int and 1<=a['printed_page']<=10000)
    elif op=='READ_COMPARISON':
        require(set(a)==set(SLOTS)|{'limit'})
        selectors=[a[k] for k in SLOTS if a[k]!='none']
        require(2<=len(selectors)<=4 and len(selectors)<=limit)
        require(all(isinstance(x,str) for x in selectors) and len(set(selectors))==len(selectors))
        for selector in selectors:parse_selector(selector)
    elif op=='FIND_RASAIL':
        require(set(a)=={'query','epistle','offset','limit'} and type(a['epistle']) is int and 0<=a['epistle']<=52 and isinstance(a['query'],str) and 1<=len(a['query'].strip())<=128 and bool(rasail_normalize(a['query'].strip())))
    elif op=='READ_RASAIL':
        require(set(a)=={'epistle','block','offset','limit'} and type(a['epistle']) is int and 1<=a['epistle']<=52 and type(a['block']) is int and 1<=a['block']<=10000)
    else: raise ValueError('Unknown operation')
    r=reader_factory(req['endpoint'],req['username'],req['password'],req['timeout_ms']);r.marker()
    if op in ('SEARCH_SOURCES','SEARCH_GRAPH'):return search_index(r,req)
    if op=='READ_GRAPH':return graph_read(r,req)
    if op in ('READ_GRAPH_NODE','READ_GRAPH_RELATIONS','READ_GRAPH_SOURCES'):return graph_extended_read(r,req)
    if op=='READ_COMPARISON':return comparison_read(r,req)
    if op in ('FIND_SCHOLARSHIP','READ_SCHOLARSHIP','READ_SCHOLARSHIP_PRINTED'):return scholarship_read(r,req)
    if op in ('FIND_RASAIL','READ_RASAIL'):return rasail_read(r,req)
    if op=='READ_PASSAGE':
        target=r.target(a['segment'])
        if target is None:return {'Status':'OK','Hits':[]}
        ordinal=target['ordinal'];require(type(ordinal) is int and ordinal>0)
        rows=r.read('SELECT source_id, ordinal, payload FROM segment WHERE ordinal >= $lo AND ordinal <= $hi ORDER BY ordinal LIMIT 9;',{'lo':max(1,ordinal-a['before']),'hi':ordinal+a['after']})
        rows.sort(key=lambda x:(abs(x['ordinal']-ordinal),x['ordinal']))
        hits=list(passage_hits(rows,a['language'],req['project'],cap))
    elif op=='FIND_PASSAGES':
        # Fixed predicates. Offset counts matching source records, not excerpt chunks.
        q=a['query'].strip();lang=a['language'];predicate={'ar':'string::contains(string::lowercase(payload.ar), string::lowercase($q))','sk':'string::contains(string::lowercase(payload.sk), string::lowercase($q))','both':'(string::contains(string::lowercase(payload.ar), string::lowercase($q)) OR string::contains(string::lowercase(payload.sk), string::lowercase($q)))'}[lang]
        rows=r.read(f'SELECT source_id, ordinal, payload FROM segment WHERE {predicate} ORDER BY ordinal LIMIT {limit+1} START {offset};',{'q':q})
        hits=[];partial=len(rows)>limit
        for row in rows[:limit]:
            p=row['payload'];sid=row['source_id'];require(ID.fullmatch(sid) and sid==p['id'])
            for l in ('ar','sk') if lang=='both' else (lang,):
                text=p[l];pos=text.lower().find(q.lower())
                if pos<0:partial=True;continue
                # Lowercase can expand a codepoint; derive exact excerpt by source indices, not normalized text.
                if len(text.lower())!=len(text):
                    positions=[i for i,c in enumerate(text) for _ in c.lower()]
                    if pos>=len(positions):partial=True;continue
                    pos=positions[pos]
                start=max(0,pos-cap//3);end=min(len(text),start+cap)
                while units(text[start:end])>cap:end-=1
                label='Arabic working source, Hindawi H2018-II' if l=='ar' else 'Slovak working translation, Work A (not independently certified)'
                hits.append(hit(req['project'],sid,f'{sid}:{l}:cp{start}-{end}',text[start:end],label,CORPUS_SHA,sid));break
        return {'Status':'PARTIAL' if partial else 'OK','Hits':hits}
    else:
        layer=a['layer'];rows=r.read(f'SELECT source_id, ordinal, segment_ids, payload FROM {layer} WHERE $sid IN segment_ids ORDER BY ordinal LIMIT 100;',{'sid':a['segment']});hits=[]
        for row in rows:
            p=row['payload'];sid=row['source_id'];require(sid==p['id'] and a['segment'] in row['segment_ids'] and (a['segment'] in p.get('segment_ids',[]) or a['segment']==p.get('segment_id')))
            for field in FIELDS[layer]:
                v=p.get(field)
                if v is None or v=='' or v==[]:continue
                if isinstance(v,list):v=json.dumps(v,ensure_ascii=False,separators=(',',':'))
                require(isinstance(v,str))
                for start,end,chunk in chunks(v,cap):
                    if chunk.strip():hits.append(hit(req['project'],sid,f'{layer}:{sid}:{field}:cp{start}-{end}',chunk,'Work B editorial/model annotation; not primary text or independent certification',WORKB_SHA,a['segment']))
    return {'Status':'PARTIAL' if len(hits)>offset+limit else 'OK','Hits':hits[offset:offset+limit]}

def main():
    try:
        raw=sys.stdin.buffer.read(16385);require(len(raw)<=16384)
        result=execute(json.loads(raw))
    except TimeoutError:result={'Status':'TIMEOUT','Hits':[]}
    except Exception:result={'Status':'UNAVAILABLE','Hits':[],'FailureCode':'IKHWAN_READ_OR_CONTRACT'}
    sys.stdout.buffer.write(json.dumps(result,ensure_ascii=False,separators=(',',':')).encode('utf-8'))
if __name__=='__main__':main()
