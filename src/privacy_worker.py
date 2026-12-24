"""Local, single-request-at-a-time G13 worker. Only ASCII frames cross stdio."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sys

# M03 deterministic rules and M04.3 B2 boundary repairs.
# Label-bound patterns intentionally avoid unconstrained proper-name guessing.
RULES={
 'EMAIL': [r'(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+(?![\w-])',r'(?i)(?<!\w)[\w.+-]+\s*(?:\[at\]|\(at\))\s*[\w-]+(?:\s*(?:\[dot\]|\(dot\))\s*[\w-]+)+(?!\w)'],
 'PHONE': [r'(?<!\w)\+\d{1,3}(?:[ -]\d{2,4}){2,4}(?!\d)'],
 'PERSON': [r'(?i:kontaktná osoba|contact person):\s*(?P<value>[^\W\d_][^\W\d_\n-]*(?:[ -][^\W\d_][^\W\d_\n-]*){1,3})(?=\s*[;,])'],
 'ADDRESS': [r'(?i:(?:fiktívna )?adresa|address):\s*(?P<value>[^;\n]+?)(?=;|\.(?:\s|$)|$)'],
 'DATE_OF_BIRTH': [r'(?i:dátum narodenia|date of birth):\s*(?P<value>\d{4}-\d{2}-\d{2}|\d{1,2}\.\s+[^\W\d_]+\s+\d{4})'],
 'PERSONAL_ID': [r'(?i)(?:ID klienta|customer ID):\s*(?P<value>[A-Z0-9][A-Z0-9_-]{3,48})'],
}
COMPILED=[(t,re.compile(p)) for t,ps in RULES.items() for p in ps]

def detect(text):
    candidates=[]
    for typ,rule in COMPILED:
        for m in rule.finditer(text):
            a,b=m.span('value') if 'value' in rule.groupindex else m.span()
            if typ=='PHONE' and not 8<=sum(c.isdigit() for c in text[a:b])<=15: continue
            candidates.append((a,b,typ))
    # Filter disabled categories before resolving cross-category overlaps.
    return candidates

MAP={'PERSON_NAME':'PERSON','PERSON_ALIAS':'PERSON','EMAIL_ADDRESS':'EMAIL','PHONE_NUMBER':'PHONE','POSTAL_ADDRESS':'ADDRESS','DATE_OF_BIRTH':'DATE_OF_BIRTH','PERSON_IDENTIFIER':'PERSONAL_ID','ACCOUNT_IDENTIFIER':'PERSONAL_ID','DOCUMENT_IDENTIFIER':'PERSONAL_ID'}
TYPES=set(MAP.values())|{"QUASI_ID"}
# Only structural identifier repairs; no synthetic names or case IDs.
MONTH=r'(?:January|February|March|April|May|June|July|August|September|October|November|December|janu[aá]ra|febru[aá]ra|marca|apr[ií]la|m[aá]ja|j[uú]na|j[uú]la|augusta|septembra|okt[oó]bra|novembra|decembra)'
DATE=rf'(?:\d{{4}}-\d{{2}}-\d{{2}}|\d{{1,2}}\.\s*(?:\d{{1,2}}\.\s*|{MONTH}\s+)\d{{4}}|\d{{1,2}}/\d{{1,2}}/\d{{4}}|{MONTH}\s+\d{{1,2}},?\s+\d{{4}})'
DOB_CUE=r'(?:dátum narodenia|naroden[ýáúého]|sa narodil[ao]?|narodenie(?:\s+[\w-]+){0,3}|date of birth|born(?: on)?|DOB(?:\s+for\s+[^\W\d_][^\W\d_\n-]*(?:[ -][^\W\d_\n-]+){0,8})?)'
ID_CUE=r'(?:ID klienta|customer ID|číslo(?:\s+[\w-]+){0,2}\s+klienta|evidenčné číslo|referenčný kód|member number|document ID(?:\s+for\s+[^\W\d_][^\W\d_\n-]*(?:[ -][^\W\d_\n-]+){0,8})?)'
PATTERNS=[
 ('EMAIL',r'(?<![\w.+-])[\w.+-]+\s+AT\s+[\w-]+(?:\s+DOT\s+[\w-]+)+(?!\w)'),
 ('PHONE',r'(?<![\w+])(?:\+\d{1,3}[ -]?)?\(\d{2,4}\)[ -]?\d{2,4}[ -]\d{3,4}(?!\d)'),
 ('DATE_OF_BIRTH',rf'(?i)\b{DOB_CUE}\s*(?:is|je|:|,)?\s*(?P<value>{DATE})(?!\d)'),
 ('PERSONAL_ID',rf'(?i:\b{ID_CUE}\s*(?:is|je|:)?\s*)(?P<value>[A-Z0-9][A-Z0-9/_-]{{3,48}})(?![\w/-])'),
]
PATTERNS=[(t,re.compile(p)) for t,p in PATTERNS]
ZIP_SUFFIX=re.compile(r',\s*[A-Z]{2}\s+\d{5}(?:-\d{4})?(?!\d)')
def repairs(text):
    spans=set(detect(text))
    for label,pat in PATTERNS:
        for m in pat.finditer(text):
            a,b=m.span('value') if 'value' in pat.groupindex else m.span()
            if label=='PHONE' and not 8<=sum(c.isdigit() for c in text[a:b])<=15: continue
            if label=='PERSONAL_ID' and not (any(c.isdigit() for c in text[a:b]) and any(c.isalpha() for c in text[a:b])): continue
            spans.add((a,b,label))
    return spans
def refine(text,raw):
    spans=set()
    for s in raw:
        a,b=s['start'],s['end']; label=MAP.get(s['label'],s['label'])
        if label not in TYPES: continue
        if label=='ADDRESS' and text[a:b].strip().isdigit(): continue
        if label=='PHONE' and a>0 and text[a-1]=='(' and ')' in text[a:b]: a-=1
        if label=='ADDRESS' and not text[a:b].strip().isdigit():
            m=ZIP_SUFFIX.match(text,b)
            if m and any(c.isalpha() for c in text[a:b]): b=m.end()
        spans.add((a,b,label))
    return spans

GROUPS = {
    "Authentication": "AUTH_SECRET PAYMENT_CARD_SECURITY",
    "Identifiers": "PERSONAL_ID DATE_OF_BIRTH",
    "Contact": "EMAIL PHONE CONTACT_HANDLE",
    "Financial": "BANK_ACCOUNT_IDENTIFIER PAYMENT_CARD",
    "Names": "PERSON",
    "Location": "ADDRESS LOCATION GEO_LOCATION",
    "Sensitive": ("HEALTH_DATA RELIGION_OR_BELIEF SEXUAL_ORIENTATION ETHNIC_ORIGIN "
                  "TRADE_UNION_MEMBERSHIP POLITICAL_OPINION BIOMETRIC_DATA CRIMINAL_OFFENCE_DATA"),
    "Indirect": "QUASI_ID DEVICE_IDENTIFIER IP_ADDRESS VEHICLE_IDENTIFIER IDENTIFYING_LINK PERSON_ATTRIBUTE",
}
CATEGORY = {label: key for key, labels in GROUPS.items() for label in labels.split()}
MAP.update({label: label for label in CATEGORY})
TYPES.update(CATEGORY)
CATEGORY["FINANCIAL_AMOUNT"] = "Financial"
EXPANDED = {"PROPER_NAME": "PERSON", "PERSON_ROLE_OR_TITLE": "QUASI_ID",
            "DOCUMENT_REFERENCE": "PERSONAL_ID", "FINANCIAL_AMOUNT": "FINANCIAL_AMOUNT",
            "ORGANIZATION_NAME": "QUASI_ID", "DATE_TIME": "QUASI_ID", "URL": "IDENTIFYING_LINK"}
EXTRA = [
    ("AUTH_SECRET", r"""(?i)\b(?:bearer\s+|(?:password|passwd|heslo|token|secret|api[_ -]?key|authorization)["']?\s*[:=]\s*["']?(?:bearer\s+)?)(?P<value>[^\s,;"']+)"""),
    ("AUTH_SECRET", r"\b(?:sk-|ghp_|github_pat_)[a-zA-Z0-9_-]{12,}"),
    ("PERSONAL_ID", r"\b\d{6}/\d{3,4}\b|\b\d{3}-\d{2}-\d{4}\b"),
    ("PHONE", r"(?<!\w)(?:\+\d{9,15}|0\d{3}[ -]?\d{3}[ -]?\d{3})(?!\d)"),
    ("BANK_ACCOUNT_IDENTIFIER", r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?\b"),
    ("PAYMENT_CARD", r"(?<!\d)\d(?:[ -]?\d){12,18}(?!\d)"),
    ("PERSON", r"(?i:\b(?:name|meno|contact person|kontaktná osoba):[ \t]*)(?P<value>[^\W\d_]+(?:[ -][^\W\d_]+){0,3})"),
    ("LOCATION", r"(?i)\b(?:city|location|mesto|bydlisko):[ \t]*(?P<value>[^,;\n.]+)"),
    ("HEALTH_DATA", r"(?i)\b(?:diagnosis|diagnóza|religion|vierovyznanie|ethnicity|orientation):[ \t]*(?P<value>[^;\n.]+)"),
    ("IP_ADDRESS", r"\b(?:\d{1,3}\.){3}\d{1,3}\b"),
    ("QUASI_ID", r"(?i)\b(?:age|vek|employer|zamestnávateľ):[ \t]*(?P<value>[^,;\n.]+)"),
]
HIGH = [
    ("PERSON", r"\b[A-ZÁ-Ž][a-zá-ž]+ [A-ZÁ-Ž][a-zá-ž]+\b"),
    ("AUTH_SECRET", r"(?<!\w)(?=[\w-]*\d)(?=[\w-]*[a-zA-Z])[\w-]{24,}\b"),
    ("PERSONAL_ID", r"\b[A-Z]{1,4}[-/]?\d{5,12}\b"),
    ("CONTACT_HANDLE", r"(?<!\w)@[\w.-]+"),
    ("QUASI_ID", DATE),
    ("LOCATION", r"(?i:\b(?:in|from|v|zo?) )(?P<value>[A-ZÁ-Ž][a-zá-ž]{3,})"),
    ("HEALTH_DATA", r"(?i)\b(?:diabetes|cukrovka|HIV|cancer|rakovina)\b"),
]
detector = None


def infer(text):
    global detector
    if detector is None:
        root = Path(sys.executable).resolve().parents[2]
        model = root / "model"
        manifest = Path(__file__).with_name("privacy-model.json")
        pins = {(root if name == "pii_detector.py" else model) / name: digest
                for name, digest in json.loads(manifest.read_bytes()).items()}
        for path, digest in pins.items():
            with path.open("rb") as f:
                if hashlib.file_digest(f, "sha256").hexdigest() != digest:
                    raise ValueError()
        os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
        sys.path.insert(0, str(root))
        from pii_detector import PIIDetector
        detector = PIIDetector(str(model), device="cpu", onnx="onnx/model_quantized.onnx")
    return detector.predict(text)


def protect(text, levels):
    if set(levels) != set(GROUPS) or not set(levels.values()) <= {"OFF","LOW","MEDIUM","HIGH"}:
        raise ValueError()
    def level(label):
        return levels[CATEGORY[label]]
    spans = {s for s in repairs(text) if level(s[2]) != "OFF"}
    for rules, allowed in [(EXTRA, {"LOW","MEDIUM","HIGH"}), (HIGH, {"HIGH"})]:
        for label, pattern in rules:
            if level(label) in allowed:
                for m in re.finditer(pattern, text):
                    a, b = m.span("value") if "value" in m.groupdict() else m.span()
                    spans.add((a, b, label))
    if set(levels.values()) & {"MEDIUM","HIGH"}:
        raw = infer(text)
        for s in raw:
            if not 0 <= s["start"] < s["end"] <= len(text) or text[s["start"]:s["end"]] != s["text"]:
                raise ValueError()
            label = EXPANDED.get(s["label"])
            if label and level(label) == "HIGH":
                spans.add((s["start"], s["end"], label))
        spans.update(s for s in refine(text, raw) if level(s[2]) in {"MEDIUM","HIGH"})

    # Repeat exact references across context sections, including uncued mentions.
    if len(spans) > 1024:
        raise ValueError()
    for value, label in sorted({(text[a:b], label) for a, b, label in spans}):
        if len(value) >= 3:
            for m in re.finditer(r"(?<!\w)" + re.escape(value) + r"(?!\w)", text):
                spans.add((*m.span(), label))
    # Union overlaps so a shorter prediction cannot expose a suffix.
    merged = []
    for a, b, label in sorted(spans, key=lambda s: (s[0], -s[1], s[2])):
        if merged and a < merged[-1][1]:
            prev = merged[-1]
            prev[1] = max(prev[1], b)
            if CATEGORY[label] == "Authentication":
                prev[2] = label
        else:
            merged.append([a, b, label])
    nonce = secrets.token_hex(8)
    if nonce in text:
        raise ValueError()
    tokens, restore, parts = {}, {}, []
    withheld = {text[a:b] for a, b, label in merged if CATEGORY[label] == "Authentication"}
    pos = 0
    for a, b, label in merged:
        value = text[a:b]
        token = tokens.setdefault(value, f"[[{label}_{len(tokens)+1}_{nonce}]]")
        if value not in withheld:
            restore[token] = value
        parts.extend((text[pos:a], token))
        pos = b
    return dict(payload="".join(parts) + text[pos:], restore=restore, count=len(merged))


def frame(line):
    data = json.loads(base64.b64decode(line, validate=True))
    result = protect(data["text"], data["levels"])
    return base64.b64encode(json.dumps(result).encode()).decode()


for line in sys.stdin:
    try:
        reply = frame(line.strip())
    except Exception:
        reply = "ERROR"
    print(reply, flush=True)
    del line, reply
