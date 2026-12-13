"""Local subprocess bridge; JSON on stdin/stdout, no credentials in argv.

Relation records are model extractions, not source passages. The trusted host
assigns MODEL_CLAIM. This bridge never interprets the user's natural language.
"""
import json
import sys
from relations import ShishuoUnavailable
from evidence import ShishuoEvidenceReader


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def pack_relations(result, project, corpus, limit, max_chars):
    if type(limit) is not int or not 1 <= limit <= 8:
        raise ValueError('Invalid total limit')
    if type(max_chars) is not int or not 1 <= max_chars <= 1024:
        raise ValueError('Invalid excerpt bound')
    if result['status'] == 'NO_PREDICATES':
        return {'Status': 'NO_PREDICATES', 'Hits': []}
    groups = result['groups']
    if result['status'] not in ('OK', 'PARTIAL', 'NO_MATCHES') or not groups:
        raise ValueError('Invalid relation result')
    # Fair interleaving across sides, with one shared total limit. A self-loop
    # can occur in both groups; preserve each directional observation.
    candidates = []
    for i in range(max(len(g['claims']) for g in groups.values())):
        for g in groups.values():
            if i < len(g['claims']):
                candidates.append(g['claims'][i])
    hits = []
    partial = result['status'] == 'PARTIAL' or len(candidates) > limit
    for c in candidates:
        if len(hits) >= limit:
            break
        cl = c['extraction']
        # Preserve formal fields and audit verdict as attributed metadata;
        # do not confuse audit reasoning with the original passage.
        text = compact({'direction': c['direction'], 'predicate': cl['predicate'],
                        'subject': cl['subject'], 'object': cl['object'],
                        'polarity': cl['polarity'], 'modality': cl['modality'],
                        'description_sk': cl['description_sk'],
                        'source_basis': cl.get('source_basis'),
                        'evidence_ids': cl.get('evidence_ids', [cl.get('evidence_id')]),
                        'model_audit_verdict': c['model_audit']['verdict'],
                        'repair_candidate_id': c['repair_candidate_id']})
        # PowerShell uses UTF-16 code units for Length, not Python codepoints.
        if len(text.encode('utf-16-le')) // 2 > max_chars:
            partial = True
            continue
        hits.append({'project_id': project, 'corpus': corpus, 'text': text,
                     'attribution': 'Shishuo model extraction (not original source)',
                     'source_id': c['graph_id'],
                     'locator': 'claim:' + c['story_id'] + ':' + c['claim_id'] + ':' + c['direction'],
                     'revision': result['fingerprint'], 'scope': c['story_id'],
                     'polarity': {'affirmed': 'AFFIRMS', 'negated': 'DENIES'}.get(cl['polarity'], 'UNSPECIFIED'),
                     'modality': {'stated': 'ASSERTED', 'reported': 'REPORTED',
                                  'intended': 'UNSPECIFIED'}.get(cl['modality'], 'UNSPECIFIED')})
    return {'Status': 'PARTIAL' if partial else 'OK', 'Hits': hits}


def pack_evidence(result, project, corpus, max_chars):
    if type(max_chars) is not int or not 1 <= max_chars <= 1024:
        raise ValueError('Invalid excerpt bound')
    partial = result['status'] == 'PARTIAL'
    hits = []
    for p in result['paragraphs']:
        # Never silently truncate a source paragraph. Preserve original text and basis.
        if len(p['text'].encode('utf-16-le')) // 2 > max_chars:
            partial = True
            continue
        hits.append({'project_id': project, 'corpus': corpus, 'text': p['text'],
                     'attribution': 'Shishuo corpus passage; basis=' + p['basis'],
                     'source_id': p['graph_id'], 'locator': result['story'] + ':' + p['paragraph'],
                     'revision': result['fingerprint'], 'scope': result['story'],
                     'polarity': 'UNSPECIFIED', 'modality': 'UNSPECIFIED'})
    return {'Status': 'PARTIAL' if partial else 'OK', 'Hits': hits}


def execute(request):
    reader = ShishuoEvidenceReader(request['endpoint'], request['username'], request['password'])
    args = request['arguments']
    if request['operation'] == 'GET_EVIDENCE':
        result = reader.get_evidence(request['fingerprint'], args['story'], args['paragraphs'], args['limit'], request['timeout_ms'])
        return pack_evidence(result, request['project'], request['corpus'], request['max_chars'])
    if request['operation'] == 'LIST_PREDICATES':
        return reader.list_predicates(request['fingerprint'], request['timeout_ms'])
    if request['operation'] != 'FIND_RELATIONS':
        raise ValueError('Unknown operation')
    limit = args['limit']
    if type(limit) is not int or not 1 <= limit <= 8 or (args['direction'] == 'both' and limit < 2):
        raise ValueError('Invalid total limit')
    # Query at most the total budget per side; packing enforces the shared cap.
    result = reader.find_relations(request['fingerprint'], args['person'], args['selector'],
                                   args['direction'], limit, request['timeout_ms'])
    try:
        return pack_relations(result, request['project'], request['corpus'], limit, request['max_chars'])
    except (ValueError, KeyError, TypeError, UnicodeError) as exc:
        raise BridgeFailure('PACK_CONTRACT') from None


class BridgeFailure(RuntimeError):
    pass


# Only emit fixed codes; never serialize exception text, SQL, input or credentials.
_READ_FAILURES = {
    'Invalid or unexpected Shishuo corpus marker.': 'CORPUS_MARKER',
    'Shishuo read unavailable.': 'RPC_TRANSPORT',
    'Shishuo response exceeds size limit.': 'RPC_SIZE',
    'Invalid Shishuo query response.': 'RPC_RESPONSE',
    'Predicate inventory exceeds bound.': 'PREDICATE_BOUND',
    'Invalid predicate inventory.': 'PREDICATE_CONTRACT',
    'Invalid or mismatched directional claim.': 'CLAIM_CONTRACT',
    'Relation query exceeded fixed row bound.': 'RELATION_BOUND',
    'Duplicate directional claim identity.': 'CLAIM_DUPLICATE',
    'Invalid or oversized evidence adjacency.': 'EVIDENCE_ADJACENCY',
    'Invalid evidence story identity.': 'EVIDENCE_STORY',
    'Invalid evidence paragraph identity.': 'EVIDENCE_PARAGRAPH',
}

def unavailable(code):
    return {'Status': 'UNAVAILABLE', 'Hits': [], 'FailureCode': code}


def main():
    stage = 'REQUEST_DECODE'
    try:
        raw = sys.stdin.buffer.read(16385)
        if len(raw) > 16384:
            raise ValueError('Request too large')
        # Windows PowerShell 5.1's redirected StreamWriter may emit a UTF-8
        # preamble before the raw payload. Accept one leading BOM only.
        request = json.loads(raw.decode('utf-8-sig'))
        stage = 'REQUEST_OR_RELATION_CONTRACT'
        result = execute(request)
    except TimeoutError:
        result = {'Status': 'TIMEOUT', 'Hits': []}
    except ShishuoUnavailable as exc:
        result = unavailable(_READ_FAILURES.get(str(exc), 'RPC_UNAVAILABLE'))
    except BridgeFailure:
        result = unavailable('PACK_CONTRACT')
    except (ValueError, KeyError, TypeError, OSError):
        result = unavailable(stage)
    # Avoid printing exception text or input; it may contain private data.
    sys.stdout.buffer.write(compact(result).encode('utf-8'))


if __name__ == '__main__':
    main()
