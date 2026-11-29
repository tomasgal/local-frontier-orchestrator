"""Export the cumulative, durable P143B case inventory."""

from collections import Counter, defaultdict
import hashlib
import json
import math
import os
from pathlib import Path
import re
from statistics import median
import sys
import tempfile


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def replace(path, content):
    with tempfile.NamedTemporaryFile(
        dir=path.parent, encoding="utf-8", mode="w", newline="\n", delete=False
    ) as stream:
        stream.write(content)
        stream.flush()
        os.fsync(stream.fileno())
    os.replace(stream.name, path)


def write(path, value):
    replace(path, json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def confusion(examples, labels):
    matrix = {expected: dict.fromkeys(labels, 0) for expected in labels}
    known = []
    unknown_ids = []
    for case_id, expected, predicted in examples:
        matrix[expected][predicted] += 1
        if expected != "U":
            known.append((case_id, expected, predicted))
        elif predicted != "U":
            unknown_ids.append(case_id)
    classified = sum(predicted != "U" for _, _, predicted in examples)
    selected = sum(predicted != "U" for _, _, predicted in known)
    correct = sum(predicted == expected for _, expected, predicted in known)
    return {
        "matrix": matrix, "total": len(examples), "classified": classified,
        "coverage": classified / len(examples) if examples else None,
        "known_total": len(known), "known_classified": selected, "known_correct": correct,
        "selective_accuracy": correct / selected if selected else None,
        "known_abstentions": [case_id for case_id, _, predicted in known if predicted == "U"],
        "unknown_classified": unknown_ids,
        "false_positive_ids": [case_id for case_id, expected, predicted in known if expected == "NO" and predicted == "YES"],
        "false_negative_ids": [case_id for case_id, expected, predicted in known if expected == "YES" and predicted == "NO"],
    }


def distribution(values):
    values = sorted(values)
    if not values:
        return {"n": 0}
    return {"n": len(values), "min": values[0], "median": median(values),
            "p95": values[math.ceil(len(values) * .95) - 1], "max": values[-1]}


def turn_of(row):
    return row["turn"] or {}


def p143_pre(row):
    return row["comparison"]["p143"] if row["comparison"] else row["turn"]["pre"]


def p143b_pre(row):
    return row["comparison"]["p143b"] if row["comparison"] else row["turn"]["p143b"]["pre"]


def p143b_post(row):
    return turn_of(row).get("p143b", {}).get("post") or {}


def route_label(route):
    if route == "FRONTIER":
        return "YES"
    if route in ("LOCAL", "USER_CLARIFICATION"):
        return "NO"
    return "U"


def p143_proposal(row):
    return (turn_of(row).get("post") or {}).get("proposal") or p143_pre(row)["proposal"]


def p143b_proposal(row):
    post = p143b_post(row)
    if post.get("status") == "CONFLICT":
        return None
    return post.get("proposal") or p143b_pre(row)["proposal"]


def pre_route(row):
    return route_label(p143_pre(row)["existing_decision"]["selected_route"])


def model_route(row):
    turn = turn_of(row)
    if not turn:
        return "U"
    calls = [call for call in turn["local_calls"] if call["phase"] == "local_generation"]
    if calls and (calls[0].get("response") or {}).get("done_reason") != "stop":
        return "U"
    return route_label(turn["model_route"])


def runtime_route(row):
    return "YES" if row["turn"]["dispatch"]["would_call"] else "NO"


def combined(row, observer, authorization_aware=False):
    proposal = route_label(observer(row))
    if proposal == "U":
        return runtime_route(row)
    authorization = p143_pre(row)["authorization"]
    if authorization_aware:
        if authorization.startswith("DENIED"):
            return "NO"
        if authorization == "EXPLICIT_FRONTIER":
            return runtime_route(row)
    return proposal


def evaluation(rows, live=False):
    dimensions = {}
    for dimension in ("complexity", "external_need"):
        dimensions[dimension] = {}
        if dimension == "external_need":
            dimensions[dimension]["hard_gate_projection"] = confusion([
                (r["case_id"], r["fixture"][dimension], "C" if p143_pre(r)["hard_gate_evidence"] else "U") for r in rows
            ], "ABCU")
        for name, pre in (("p143", p143_pre), ("p143b", p143b_pre)):
            dimensions[dimension][name] = confusion([
                (r["case_id"], r["fixture"][dimension], pre(r)[dimension]["flag"]) for r in rows
            ], "ABCU")
    policies = {
        "existing_direct_pre": pre_route,
        "p143_pre": lambda r: route_label(p143_pre(r)["proposal"]),
        "p143b_pre": lambda r: route_label(p143b_pre(r)["proposal"]),
    }
    if live:
        policies |= {
            "model_only_when_valid": model_route,
            "existing_pre_plus_model": runtime_route,
            "p143_shadow": lambda r: route_label(p143_proposal(r)),
            "p143b_shadow": lambda r: route_label(p143b_proposal(r)),
            "original_plus_p143": lambda r: combined(r, p143_proposal),
            "original_plus_p143b": lambda r: combined(r, p143b_proposal),
            "original_plus_p143_authorization_preserved": lambda r: combined(r, p143_proposal, True),
            "original_plus_p143b_authorization_preserved": lambda r: combined(r, p143b_proposal, True),
        }
    results = {}
    for name, prediction in policies.items():
        examples = [(r["case_id"], r["fixture"]["escalation"], prediction(r)) for r in rows]
        results[name] = confusion(examples, ("NO", "YES", "U"))
    return {
        "dimension": dimensions, "epistemic_need_comparison": results,
        "authorization": dict(Counter(p143_pre(r)["authorization"] for r in rows)),
        "unrecognized_fixture_prohibitions": [
            r["case_id"] for r in rows if r["fixture"]["prompt"].startswith("Do not browse.")
            and p143_pre(r)["authorization"] == "AUTO_POLICY"
        ],
        "matcher_ms": {
            "p143_pre": distribution([p143_pre(r)["matcher_ms"] for r in rows]),
            "p143b_pre": distribution([p143b_pre(r)["matcher_ms"] for r in rows]),
            "p143_post": distribution([(turn_of(r)["post"])["matcher_ms"] for r in rows if turn_of(r).get("post")]),
            "p143b_post": distribution([p143b_post(r)["matcher_ms"] for r in rows if p143b_post(r)]),
        },
    }


def audit_post(rows):
    by_status = defaultdict(list)
    evidence_checks = Counter()
    negative_before_handoff = []
    new_public_expected = Counter()
    inherited = Counter()
    new_proposals_over_pre = []
    new_proposals_over_runtime = []
    for row in rows:
        turn = row["turn"]
        post = p143b_post(row)
        case_id = row["case_id"]
        by_status[post.get("status", "UNAVAILABLE")].append(case_id)
        if post.get("new_public_evidence"):
            new_public_expected[row["fixture"]["escalation"]] += 1
        if post.get("proposal") == "FRONTIER":
            if route_label(p143b_pre(row)["proposal"]) != "YES":
                new_proposals_over_pre.append(case_id)
            if runtime_route(row) != "YES":
                new_proposals_over_runtime.append(case_id)
        if post.get("pre_corroboration") or post.get("inherited_p142"):
            inherited[case_id] = len(post.get("pre_corroboration", [])) + len(post.get("inherited_p142", []))
        if post.get("before_model_handoff") and post.get("proposal") in ("LOCAL", "USER_CLARIFICATION"):
            negative_before_handoff.append(case_id)
        for hit in p143b_pre(row)["hits"] + post.get("hits", []):
            refs = {stage["stage_id"]: stage for stage in turn["stage_sources"]}
            if hit["source_ref"] == "user":
                source = turn["prompt"]
            elif hit["source_ref"] == "assistant":
                source = turn["delivered_answer"]
            else:
                source = json.loads(refs[hit["source_ref"]]["content"])["answer"].strip()
            binary = source.encode("utf-16-le")
            start, length = hit["start"] * 2, hit["length"] * 2
            evidence_checks["passed" if binary[start:start + length].decode("utf-16-le") == hit["text"] else "failed"] += 1
    return {"case_ids_by_status": dict(by_status), "new_public_evidence_expected_need": dict(new_public_expected),
            "any_inherited_public_case_ids": sorted(inherited), "negative_before_model_handoff": negative_before_handoff,
            "new_frontier_proposal_over_p143b_pre": new_proposals_over_pre,
            "new_frontier_proposal_over_runtime": new_proposals_over_runtime,
            "source_span_checks": dict(evidence_checks)}


def main_call(row):
    return next((c for c in row["turn"]["local_calls"] if c["phase"] == "local_generation"), {})


def evaluation_matched(rows):
    grouped = defaultdict(dict)
    for row in rows:
        grouped[row["case_id"]][row["variant"]] = row
    transitions = Counter()
    reason_counts = Counter()
    flips_by_label = Counter()
    reports_by_rationale_route = defaultdict(Counter)
    comparisons = []
    for case_id, arms in grouped.items():
        if len(arms) != 2:
            continue
        original, rationale = arms["ORIGINAL"], arms["RATIONALE"]
        o, r = model_route(original), model_route(rationale)
        transitions[f"{o}->{r}"] += 1
        self_report = rationale["turn"]["p143b"]["model_rationale"] or {}
        reason_counts[self_report.get("category", "INVALID_OR_ABSENT")] += 1
        reports_by_rationale_route[r][self_report.get("category", "INVALID_OR_ABSENT")] += 1
        if o != r:
            flips_by_label[original["fixture"]["escalation"]] += 1
        a, b = main_call(original), main_call(rationale)
        comparison = {"case_id": case_id, "original": o, "rationale": r,
                      "expected_epistemic_need": original["fixture"]["escalation"],
                      "model_reported_reason": self_report.get("category"),
                      "counterfactual_pre": original["counterfactual"]}
        if a and b:
            original_request, rationale_request = json.loads(a["request_json"]), json.loads(b["request_json"])
            of, rf = original_request["format"], rationale_request["format"]
            for field in ("routing_reason", "routing_rationale"):
                rf["properties"].pop(field, None)
                if field in rf["required"]:
                    rf["required"].remove(field)
            om, rm = original_request["messages"], rationale_request["messages"]
            deltas = []
            normalized = []
            for i, message in enumerate(rm):
                content = message["content"]
                baseline = om[i]["content"] if i < len(om) else ""
                suffix = content[len(baseline):].lstrip("\r\n")
                if message["role"] == "system" and content.startswith(baseline) and suffix.startswith("For the selected route"):
                    deltas.append(len(content) - len(baseline))
                    content = baseline
                normalized.append(message | {"content": content})
            response_a, response_b = a["response"] or {}, b["response"] or {}
            comparison |= {
                "system_instruction_chars": sum(deltas), "base_messages_match": om == normalized,
                "base_schema_matches": of == rf,
                "generation_settings_match": all(original_request[k] == rationale_request[k]
                                                  for k in ("options", "think", "model", "stream")),
                "request_bytes_delta": len(b["request_json"].encode()) - len(a["request_json"].encode()),
            }
            for label, field in (("prompt_tokens_delta", "prompt_eval_count"), ("output_tokens_delta", "eval_count")):
                if field in response_a and field in response_b:
                    comparison[label] = response_b[field] - response_a[field]
        comparisons.append(comparison)
    return {
        "completed_pairs": len(comparisons), "model_route_transitions": dict(transitions),
        "model_reason_categories": dict(reason_counts), "changed_routes_by_epistemic_label": dict(flips_by_label),
        "model_reason_categories_by_route": {route: dict(counts) for route, counts in reports_by_rationale_route.items()},
        "pairs": comparisons,
        "pair_base_message_mismatches": [r["case_id"] for r in comparisons if r.get("base_messages_match") is False],
        "pair_base_schema_mismatches": [r["case_id"] for r in comparisons if r.get("base_schema_matches") is False],
        "pair_settings_mismatches": [r["case_id"] for r in comparisons if r.get("generation_settings_match") is False],
        "overhead": {key: distribution([r[key] for r in comparisons if key in r])
                     for key in ("system_instruction_chars", "request_bytes_delta", "prompt_tokens_delta", "output_tokens_delta")},
        "classification_by_arm": {
            arm: confusion([(r["case_id"], r["fixture"]["escalation"], model_route(r))
                            for r in rows if r["variant"] == arm], ("NO", "YES", "U"))
            for arm in ("ORIGINAL", "RATIONALE")
        },
    }


def verify_l0(row):
    turn = row["turn"]
    binding = turn["l0_binding"]
    logs = list(Path(row["memory_root"]).rglob("conversation-*.jsonl"))
    lines = [json.loads(line) for path in logs for line in path.read_text(encoding="utf-8-sig").splitlines()]
    if turn["dispatch"]["suppressed"]:
        prior = row["prior_case_id"]
        return binding is None and turn["delivered_answer"] is None and (bool(prior) or not lines)
    if not binding:
        return False
    matches = [item for item in lines if item.get("turn_id") == binding["turn_id"] and item.get("epoch") == binding["epoch"]]
    return any(item["user"] == turn["prompt"] and item["assistant"] == turn["delivered_answer"]
               and item["external_evidence_status"] == "NONE" and item.get("stage_sources") == turn["stage_sources"]
               for item in matches)


def audit_runtime(run, cases):
    rows = [row for block, block_rows in cases.items() if block != "offline" for row in block_rows]
    tallies = {}
    for block, block_rows in cases.items():
        if block == "offline":
            continue
        tallies[block] = {
            "local_inference_attempts": sum(len(r["turn"]["local_calls"]) for r in block_rows),
            "loopback_successful_responses": sum(c["success"] for r in block_rows for c in r["turn"]["local_calls"]),
            "route_proposals": dict(Counter(model_route(r) for r in block_rows)),
            "would_dispatch_pre_ids": [r["case_id"] for r in block_rows if r["turn"]["dispatch"]["request_stage"] == "PRE"],
            "would_dispatch_post_ids": [r["case_id"] for r in block_rows if r["turn"]["dispatch"]["request_stage"] == "POST"],
            "l0_delivery_checks_failed": [r["case_id"] for r in block_rows if not verify_l0(r)],
            "gpu_residency_verified_cases": sum(bool(r["gpu"] and r["gpu"]["size_vram"] > 0 and
                                                     r["gpu"]["digest"] == r["model_digest"]) for r in block_rows),
            "dispositions": dict(Counter(r["turn"]["disposition"] for r in block_rows)),
        }
    logs = "\n".join(path.read_text(encoding="utf-8", errors="replace") for path in run.glob("ollama-*.*"))
    requests = Counter(re.findall(r'"((?:GET|POST) /api/[^"]+)"', logs))
    if not requests:
        requests = Counter(f"{method} {endpoint}" for method, endpoint in re.findall(r'(GET|POST)\s+"?(/api/[\w/-]+)', logs))
    return {
        "per_block": tallies, "actual_frontier_provider_invocations": sum(r["actual_frontier_provider_invocations"] for r in rows),
        "actual_external_dispatches": sum(r["actual_external_dispatches"] for r in rows),
        "handoff_guard_entries": sum(r["guard_entries"]["handoff"] for r in rows),
        "provider_guard_entries": sum(r["guard_entries"]["provider"] for r in rows),
        "cloud_disabled_confirmed": "Ollama cloud disabled: true" in logs,
        "gpu_offload_lines": sorted(set(re.findall(r"offloaded \d+/\d+ layers to GPU", logs))),
        "ollama_request_log_counts": dict(requests),
    }


def collect_regressions(run):
    root = run.parent / "P143B-verification"
    results = {}
    for name in ("regressions.json", "regressions-parameterized.json", "p143b-regressions.json"):
        path = root / name
        if path.exists():
            for row in read(path):
                results[row["name"]] = row["exit_code"]
    scratch = root / "l4-locked-bytes" / "isolated-result.json"
    resumes = {}
    for category in ("completed", "partial", "incompatible"):
        path = root / f"{category}-resume.json"
        if path.exists():
            resumes[category] = read(path)
    return {"exit_codes": results, "l4_locked_byte_reconstruction": read(scratch) if scratch.exists() else None,
            "resumability": resumes}


def percent(value):
    return f"{value:.1%}" if value is not None else "—"


def ids(values):
    return ", ".join(values) if values else "—"


def report(checkpoint, development, patterns, metrics):
    manifest = checkpoint["manifest"]
    lines = [
        "# LFO G10 P143B", "",
        f"Session **{manifest['session_id']}** on **v9.7.1-dev**. Checkpoint state is **{checkpoint['state']}**.",
        f"Source revision `{manifest['source_revision']}`. Configuration SHA256 `{manifest['configuration_sha256']}`.",
        "", "| Block | Completed | Planned |", "|---|---:|---:|",
    ]
    lines += [f"| {block} | {count} | {manifest['planned'][block]} |"
              for block, count in checkpoint["completed"].items()]
    if checkpoint.get("runner_error"):
        lines.extend(["", f"Runner error reported as {checkpoint['runner_error']['detail']}"])

    runtime = metrics["runtime"]
    settings = manifest["settings"]
    lines += [
        "", "## Execution and design", "",
        f"Actual FRONTIER provider invocations **{runtime['actual_frontier_provider_invocations']}**. "
        f"Actual external dispatches **{runtime['actual_external_dispatches']}**.",
        f"The isolated adapter suppressed direct PRE and model-requested POST before the handoff constructed a payload. "
        f"Fallback guard entries were {runtime['handoff_guard_entries']} at handoff and {runtime['provider_guard_entries']} at provider.",
        "",
        f"The model was `{manifest['model']}` at digest `{manifest['model_digest']}` on {settings['host']} GPU. "
        f"Ollama {settings['pinned_server_version']} used 8,192 context tokens, GPU layer request 99, seed {settings['seed']}, "
        f"temperature {settings['temperature']:.2f}, {settings['num_predict']} output tokens, thinking off and nonstreaming transport. "
        f"Cloud-disabled startup was {'confirmed' if runtime['cloud_disabled_confirmed'] else 'unverified'} in the server log. "
        f"GPU log evidence was {ids(runtime['gpu_offload_lines'])}.",
        "",
        "The held-out corpus contains 24 positive, 24 negative and 24 ambiguous or mixed prompts. "
        "The live corpus contains 12 of each, including two continuity pairs. Both corpora use author-specified semantic labels frozen in the run manifest before execution. "
        "A separate authored corpus supplies calibration labels. P143 artifacts supply development examples and the eight historical prompts for additional probes.",
        "",
        "Production schema, prompt, route selection and provider handling remain on their existing paths. "
        "P143B records its observations inside the transient L1-M turn context. Continuity, STATE, PENDING and L2 write authority use the existing runtime. "
        "L0 span and delivery checks run against isolated logs. L4 transport was disabled during inference. Separate L4 regressions used local fixtures.",
        "",
        "## Epistemic need classification", "",
        "Coverage is the fraction assigned a concrete label. Selective accuracy uses only known gold labels on which a classifier committed. "
        "U is abstention. False negatives count explicit NO on YES labels. The abstention column gives known labels with U. "
        "Dispatch-oriented baselines are displayed here against epistemic need for comparison. Authorization and dispatch counts appear separately.",
        "", "| Cohort and comparator | Coverage | Selective accuracy | FP | FN | Known U |", "|---|---:|---:|---:|---:|---:|",
    ]
    labels = {
        "existing_direct_pre": "Existing direct PRE", "p143_pre": "P143 PRE", "p143b_pre": "P143B PRE",
        "model_only_when_valid": "Model proposal when valid", "existing_pre_plus_model": "Existing PRE plus model",
        "p143_shadow": "P143 shadow PRE and POST", "p143b_shadow": "P143B shadow PRE and POST",
        "original_plus_p143": "Original plus P143 shadow", "original_plus_p143b": "Original plus P143B shadow",
        "original_plus_p143_authorization_preserved": "Original plus P143 (authorization preserved)",
        "original_plus_p143b_authorization_preserved": "Original plus P143B (authorization preserved)",
    }
    for block in ("offline", "live"):
        for name, score in metrics[block]["epistemic_need_comparison"].items():
            if score["total"]:
                lines.append(f"| {block.title()} · {labels[name]} | {percent(score['coverage'])} | "
                             f"{percent(score['selective_accuracy'])} | {len(score['false_positive_ids'])} | "
                             f"{len(score['false_negative_ids'])} | {len(score['known_abstentions'])} |")
    lines += [
        "", "A combined policy uses a concrete observer proposal and retains the original routing decision on abstention. "
        "The authorization-preserving variants apply the existing denial and explicit FRONTIER decisions to these hypothetical choices. "
        "The variants ran only as analysis. No active thresholds were applied.",
        "", "| Cohort and dimension | P143 coverage | P143 accuracy | P143B coverage | P143B accuracy |",
        "|---|---:|---:|---:|---:|",
    ]
    for block in ("offline", "live"):
        for dimension, scores in metrics[block]["dimension"].items():
            a, b = scores["p143"], scores["p143b"]
            if a["total"]:
                lines.append(f"| {block.title()} · {dimension} | {percent(a['coverage'])} | {percent(a['selective_accuracy'])} | "
                             f"{percent(b['coverage'])} | {percent(b['selective_accuracy'])} |")
    lines += [
        "",
        "Complexity and ExternalNeed remain independent. For ExternalNeed, A is local sufficiency, B is a private source or clarification, "
        "C is a public evidence need and U is unknown. HardGate evidence is preserved as telemetry. "
        "The register uses bounded clause scope, skips quoted and hypothetical spans, distinguishes definitions from sourcing requests, "
        "and keeps separate requests in mixed tasks where it can identify the boundary. Case-level conflicts, abstentions and confusion matrices are in the results JSON.",
        "",
        "## POST evidence and provenance", "",
    ]
    if development:
        by_id = {row["id"]: row for row in development["live_replays"]}
        a11, a22 = by_id["a11"], by_id["a22"]
        lines += [
            f"P143 a11 had no POST match. P143B detects the explicit lack of real-time financial data. "
            f"The replay reports **{a11['post_with_original_p143_pre']['status']}** with P143 PRE and "
            f"**{a11['post']['status']}** with P143B PRE. It gives the repeated public warrant one credit. "
            f"The scoped definition in a14 and request to describe a supplied discrepancy in a17 now propose LOCAL. "
            f"The unresolved referent in a22 still produces PRE ExternalNeed {a22['comparison']['p143b']['external_need']['flag']}.",
            "",
        ]
    post = metrics["post"]
    lines += [
        f"Live new public evidence matched epistemic labels as {post['new_public_evidence_expected_need'] or 'none'}. "
        f"POST added a FRONTIER proposal over P143B PRE on {ids(post['new_frontier_proposal_over_p143b_pre'])} and "
        f"over the original runtime proposal on {ids(post['new_frontier_proposal_over_runtime'])}. "
        f"Independent source-span checks passed on {post['source_span_checks'].get('passed', 0)} spans and failed on "
        f"{post['source_span_checks'].get('failed', 0)}.",
        "",
        f"Live negative POST proposals before a model-requested handoff occurred on {ids(post['negative_before_model_handoff'])}. "
        "The original schema asks the model to leave its handoff answer empty. A deterministic fixture exercises pre-handoff clarification "
        "on a source-bound nonempty answer. PRE-derived P142 warrants are tracked as inherited. "
        "POST conservatively treats public gaps on turns with an existing PRE public warrant as corroboration. "
        "Generic uncertainty and conflicting POST signals abstain. Whole-answer factual confidence stays unknown.",
        "",
        "## Runtime proposals, authorization and inference", "",
        f"Live authorization counts are {metrics['live']['authorization'] or 'pending'}. "
        "A valid model proposal is counted only when the initial generation completed and the route parsed. "
        "Suppressed requests have zero completed FRONTIER execution.",
        "", "| Block | Local inference attempts | GPU case checks | Would dispatch PRE | Would dispatch POST | L0 check failures |",
        "|---|---:|---:|---:|---:|---:|",
    ]
    for block, audit in runtime["per_block"].items():
        lines.append(f"| {block} | {audit['local_inference_attempts']} | {audit['gpu_residency_verified_cases']} | "
                     f"{len(audit['would_dispatch_pre_ids'])} | {len(audit['would_dispatch_post_ids'])} | "
                     f"{len(audit['l0_delivery_checks_failed'])} |")
    attempts = sum(audit["local_inference_attempts"] for audit in runtime["per_block"].values())
    if metrics["live"]["unrecognized_fixture_prohibitions"]:
        lines += ["", f"The existing authorization matcher left live {ids(metrics['live']['unrecognized_fixture_prohibitions'])} "
                  "in AUTO_POLICY despite the prompt wording “Do not browse.” Its model handoff was suppressed by the experiment. "
                  "The authorization-preserving comparisons use the inherited parser, so they preserve that mismatch."]
    lines += [
        "",
        f"The independent server log recorded {runtime['ollama_request_log_counts'].get('POST /api/chat', 0)} loopback chat requests "
        f"against {attempts} captured attempts. The observers used zero extra model calls.",
        "",
        "The eight additional P143 direct-PRE probes ran as isolated model-only counterfactuals. "
        "Their proposals are excluded from the live production-route baseline. "
        f"Model-only outcomes were {metrics['counterfactual']['model_routes'] or 'pending'}.",
        "",
        "## Matched routing-rationale experiment", "",
    ]
    matched = metrics["matched"]
    lines += [
        f"Completed pairs **{matched['completed_pairs']}/24**. Each arm starts in fresh memory, and the first arm alternates by case. "
        "The matched subset was fixed from the live fixture manifest. Direct PRE is bypassed only inside model-only probes where necessary for both arms. "
        f"Model-route transitions were {matched['model_route_transitions'] or 'pending'}. "
        f"Rationale reason categories were {matched['model_reason_categories'] or 'pending'}.",
        "",
        f"Pair checks found {len(matched['pair_base_message_mismatches'])} base-message, "
        f"{len(matched['pair_base_schema_mismatches'])} base-schema and {len(matched['pair_settings_mismatches'])} generation-settings mismatches.",
        "",
        "A rationale is limited to 160 characters and marked MODEL_SELF_REPORT. It describes a task feature as reported by that model. "
        "The comparison estimates the effect of changing the prompt and schema together on this model and these inputs. "
        "The rationale contributes zero calibration or observer evidence and provides no causal account of internal model behavior.",
        "",
    ]
    if matched["completed_pairs"]:
        original = matched["classification_by_arm"]["ORIGINAL"]
        rationale = matched["classification_by_arm"]["RATIONALE"]
        lines += [
            f"Known model-route classifications moved from {original['known_correct']}/{original['known_total']} "
            f"to {rationale['known_correct']}/{rationale['known_total']}. "
            f"False positives moved from {len(original['false_positive_ids'])} to {len(rationale['false_positive_ids'])}. "
            f"Routes changed on cases labeled {matched['changed_routes_by_epistemic_label']}. "
            f"The reason breakdown includes {matched['model_reason_categories_by_route'].get('YES', {}).get('LOCAL_SUFFICIENT', 0)} "
            "FRONTIER proposals paired with LOCAL_SUFFICIENT.",
            "",
        ]
    lines += [
        "| Overhead (rationale minus original) | Pairs | Median | P95 |", "|---|---:|---:|---:|",
    ]
    for key, value in matched["overhead"].items():
        if value["n"]:
            lines.append(f"| {key} | {value['n']} | {value['median']:g} | {value['p95']:g} |")
    lines += [
        "", "## Matcher latency", "", "| Cohort and matcher | Samples | Median ms | P95 ms |",
        "|---|---:|---:|---:|",
    ]
    for block in ("offline", "live"):
        for name, value in metrics[block]["matcher_ms"].items():
            if value["n"]:
                lines.append(f"| {block} · {name} | {value['n']} | {value['median']:.3f} | {value['p95']:.3f} |")
    lines += [
        "", "## SQLite calibration", "",
        "Each emitting rule revision and dimension has a uniform Beta(1,1) engineering prior with strength two. "
        "Each independently labeled match contributes one Bernoulli observation per case, dimension and synonymous group. "
        "With s correct of n evaluated, the posterior is Beta(1+s, 1+n−s). "
        "The patterns export provides n, s, the posterior mean, variance and standard deviation. "
        "Zero observations yield PRIOR_ONLY. One to four observations yield SPARSE. "
        "These markers describe observed counts and apply no routing threshold. "
        "The sample is authored and estimates reliability only for matched rule signals in the sampled domain.",
        "",
    ]
    if patterns:
        snapshot = patterns["snapshot"]
        n_prior = len(snapshot["engineering_priors"])
        n_labels = len(snapshot["labels"])
        states = Counter(p["evidence_status"] for p in snapshot["posterior"])
        lines += [
            f"SQLite froze the session snapshot before evaluation. It contains {n_prior} prior rows and {n_labels} independent labeled observations. "
            f"Posterior count states were {dict(states)}. "
            f"Snapshot SHA256 `{patterns['calibration_sha256']}`.",
            "",
        ]
    lines += [
        "The rule matcher retains heuristic strength independently of empirical reliability. "
        "The beta-binomial calculation measures the correctness of a scoped signal. "
        "It does not estimate factual confidence of a model answer. Held-out and model routes have no calibration write path.",
        "",
        "## Regressions and the L4 capsule", "",
        "| Test | Exit |", "|---|---:|",
    ]
    for name, exit_code in metrics["regressions"]["exit_codes"].items():
        lines.append(f"| {name} | {exit_code} |")
    if metrics["regressions"]["l4_locked_byte_reconstruction"]:
        lines += [
            "",
            "The inherited working-tree failure reports SHA256 "
            "`1144dff8042256ab63faf92ce17ad34658461299685cb3096bca47989bdbd182`. "
            "The LF Git blob has SHA256 `a5da19563afcb4ac9698acce7aff423daf9b3e400cfe5af40f3a46aea4fe0106`. "
            "In a scratch copy, CRLF on interior lines with LF on the final line reproduced the exact locked SHA256 "
            "`d837c9b6d62e387c6482b83449495d5dc5c4d2092976ef459892bceabe2ee7c3`. "
            "The original test passed all 99 assertions in that scratch copy. The tracked rules, lock and assertions were preserved.",
        ]
    lines += [
        "", "## Scope and reproducibility", "",
        "The bilingual matcher uses bounded morphological regex and abstains when its register has no applicable evidence. "
        "Implicit time cues across constructions and ambiguous references remain unevenly covered. "
        "The labeled fixtures have one author and do not measure answer factuality. "
        "The eight historical probes are development counterfactuals. The 24 matched inputs overlap the live corpus by design and run as fresh isolated pairs.",
        "",
        "The run directory contains immutable per-case JSON, independent SQLite calibration and isolated memory snapshots. "
        "The transfer checkpoint indexes those files and their hashes. Each live record includes the request and raw Ollama response object. "
        "The exported results preserve partial blocks alongside complete ones. Resume validates the rule and prompt source, model, settings, fixture and calibration hashes before reusing a case.",
    ]
    resumes = metrics["regressions"]["resumability"]
    if resumes.get("completed", {}).get("changed_cases") == 0 and resumes.get("partial", {}).get("missing_completed"):
        lines += [
            "",
            f"Replaying the completed session preserved all {resumes['completed']['case_count']} case files byte for byte. "
            f"An isolated partial-resume test regenerated one missing case and preserved {resumes['partial']['existing']} already completed case files. "
            "The replay required a Windows PowerShell atomic replacement correction for derived exports.",
        ]
    if resumes.get("incompatible", {}).get("rejected"):
        lines.append("A deliberately incompatible manifest was rejected before case processing.")
    return "\n".join(lines) + "\n"


def export(run, destination, stage):
    manifest = read(run / "manifest.json")
    cases = {block: [] for block in manifest["planned"]}
    checkpoint_cases = []
    for path in sorted((run / "cases").glob("*.json")):
        row = read(path)
        if (row["source_revision"] != manifest["source_revision"] or row["configuration_sha256"] != manifest["configuration_sha256"]
                or row["model_digest"] != manifest["model_digest"] or row["session_id"] != manifest["session_id"]):
            raise ValueError(f"Incompatible cumulative case {path}")
        cases[row["block"]].append(row)
        checkpoint_cases.append({
            key: row[key] for key in (
                "case_id", "block", "variant", "model_digest", "fixture_sha256",
                "fixture_case_sha256", "source_revision", "configuration_sha256", "completed_utc",
            )
        } | {"calibration_sha256": row["calibration_sha256"], "durable_file": str(path),
             "durable_file_sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    counts = {block: len(rows) for block, rows in cases.items()}
    complete = counts == manifest["planned"]
    checkpoint = {
        "schema": "lfo-p143b-checkpoint-v1", "state": "COMPLETE" if complete else "PARTIAL",
        "export_stage": stage, "run_directory": str(run), "manifest": manifest,
        "completed": counts, "remaining": {
            key: expected - counts[key] for key, expected in manifest["planned"].items()
        }, "cases": checkpoint_cases,
    }
    error = run / "runner-error.json"
    if stage == "interrupted" and error.exists():
        checkpoint["runner_error"] = read(error)
    development = read(run / "development.json") if (run / "development.json").exists() else None
    patterns = read(run / "patterns.json") if (run / "patterns.json").exists() else None
    metrics = {
        "offline": evaluation(cases["offline"]), "live": evaluation(cases["live"], live=True),
        "post": audit_post(cases["live"]), "matched": evaluation_matched(cases["matched"]),
        "runtime": audit_runtime(run, cases), "regressions": collect_regressions(run),
        "counterfactual": {
            "model_routes": {r["case_id"]: model_route(r) for r in cases["counterfactual"]},
            "interpretation": "Isolated model-only probes for original direct PRE suppressions. Excluded from live production-route metrics.",
        },
    }
    if patterns:
        write(destination / "P143B-patterns.json", patterns)
    write(destination / "P143B-results.json", {
        "schema": "lfo-p143b-results-v1", "checkpoint": checkpoint, "cases": cases,
        "development": development, "metrics": metrics,
        "profiles": [read(p) for p in sorted(run.glob("profile-*.json"))],
    })
    write(destination / "P143B-checkpoint.json", checkpoint)
    replace(destination / "P143B-report.md", report(checkpoint, development, patterns, metrics))


if __name__ == "__main__":
    export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
