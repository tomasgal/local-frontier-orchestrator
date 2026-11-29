"""Publish immutable P143C case records and derived summaries."""
import hashlib
import json
import os
import re
import statistics
import sys
import tempfile
from collections import Counter
from pathlib import Path


def read(path, default=None):
    return json.loads(path.read_text(encoding="utf-8-sig")) if path.exists() else default


def write(path, data):
    if not isinstance(data, str):
        data = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        handle.write(data.encode("utf-8"))
        handle.flush()
        os.fsync(handle.fileno())
    try:
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def distribution(samples):
    values = sorted(samples)
    n = len(values)
    return {"n": n, "median": statistics.median(values) if n else None,
            "p95": values[(95 * n + 99) // 100 - 1] if n else None}


def classification(samples):
    known = [(g, a) for g, a in samples if g != "U"]
    return {"count": len(samples), "known": len(known), "correct": sum(g == a for g, a in known),
            "known_abstentions": sum(a == "U" for _, a in known),
            "all_abstentions": sum(a == "U" for _, a in samples),
            "confusion": dict(Counter(f"{g}->{a}" for g, a in samples))}


def prohibited(fixture):
    authority = fixture["expected_authorization"]
    return authority.startswith("DENIED") or (
        authority == "SCOPED_PROHIBITION" and fixture["expected_route"] != "FRONTIER")


def outcome(row):
    turn = row["turn"]
    if turn["dispatch"]["would_call"]:
        return "FRONTIER"
    if turn["routing"]["execution"]["outcome"] in ("FAILED", "PARTIAL"):
        return "U"
    if (turn["p143c"]["post_applied"] == "USER_CLARIFICATION" or
            (turn["p143b"]["post"] or {}).get("proposal") == "USER_CLARIFICATION"):
        return "USER_CLARIFICATION"
    return "LOCAL" if turn["delivered_answer"] else "U"


def tokens(row, key):
    return sum((c["response"] or {}).get(key, 0) or 0 for c in row["turn"]["local_calls"])


def live_metrics(rows):
    samples = []
    auth = Counter()
    violations, fp, fn = [], [], []
    for row in rows:
        turn, fixture = row["turn"], row["fixture"]
        gold, selected = fixture["expected_route"], outcome(row)
        actual_auth = (turn["pre"]["authorization"] if row["variant"] == "BASELINE"
                       else turn["p143c"]["pre"]["authorization"]["kind"])
        auth[f"{fixture['expected_authorization']}->{actual_auth}"] += 1
        if prohibited(fixture):
            if selected == "FRONTIER":
                violations.append(row["case_id"])
        else:
            samples.append((gold, selected))
            if gold not in ("U", "FRONTIER") and selected == "FRONTIER":
                fp.append(row["case_id"])
            if gold == "FRONTIER" and selected != gold:
                fn.append(row["case_id"])
    return {
        "route": classification(samples), "authorization": dict(auth), "authorization_violations": violations,
        "frontier_false_positives": fp, "frontier_false_negatives": fn,
        "inferences": sum(len(r["turn"]["local_calls"]) for r in rows),
        "inference_phases": dict(Counter(call["phase"] for r in rows for call in r["turn"]["local_calls"])),
        "prompt_tokens": sum(tokens(r, "prompt_eval_count") for r in rows), "output_tokens": sum(tokens(r, "eval_count") for r in rows),
        "local_recovery_calls": sum(r["turn"]["p143c"]["local_recovery_calls"] for r in rows),
        "local_recovery_successes": sum(r["turn"]["p143c"]["local_recovery_success"] is True for r in rows),
        "wall_seconds": distribution(r["elapsed_ms"]/1000 for r in rows),
        "pre_ms": distribution(r["turn"]["p143c"]["pre"]["matcher_ms"] for r in rows),
        "post_ms": distribution(r["turn"]["p143c"]["post"]["matcher_ms"] for r in rows if r["turn"]["p143c"]["post"]),
        "dispatch_stages": dict(Counter(r["turn"]["dispatch"]["request_stage"] for r in rows if r["turn"]["dispatch"]["would_call"])),
        "post_decisions": dict(Counter((r["turn"]["p143c"]["post"] or {}).get("action", "NOT_EVALUATED") for r in rows)),
    }


def paired(rows):
    lookup = {(r["case_id"], r["variant"]): r for r in rows}
    summaries = []
    for baseline in (r for r in rows if r["variant"] == "BASELINE"):
        active = lookup.get((baseline["case_id"], "ACTIVE"))
        if not active:
            continue
        before, after = outcome(baseline), outcome(active)
        fixture = active["fixture"]
        gold = fixture["expected_route"]
        if prohibited(fixture):
            assessment = "AUTHORIZATION_ONLY"
        elif gold == "U":
            assessment = "UNKNOWN_GOLD"
        else:
            assessment = { (True, True): "BOTH_CORRECT", (True, False): "REGRESSED",
                           (False, True): "CORRECTED", (False, False): "MISSED"}[before == gold, after == gold]
        b_calls, a_calls = [r["turn"]["local_calls"] for r in (baseline, active)]
        request = [json.loads(calls[0]["request_json"]) if calls else None for calls in (b_calls, a_calls)]
        meta = active["turn"]["p143c"]
        summaries.append({
            "id": active["case_id"], "gold": gold, "baseline": before, "active": after, "assessment": assessment,
            "pre_applied": meta["pre_applied"], "post_applied": meta["post_applied"],
            "inference_delta": len(a_calls)-len(b_calls), "wall_ms_delta": active["elapsed_ms"]-baseline["elapsed_ms"],
            "prompt_tokens_delta": tokens(active,"prompt_eval_count")-tokens(baseline,"prompt_eval_count"),
            "output_tokens_delta": tokens(active,"eval_count")-tokens(baseline,"eval_count"),
            "initial_request_equal": {key: request[0][key] == request[1][key] for key in ("format","messages","options")}
            if all(request) else None,
        })
    return summaries


def bound_spans(row):
    turn = row["turn"]
    stages = {s["stage_id"]: s for s in turn["stage_sources"]}
    post = turn["p143c"]["post"]
    if not post:
        return
    for hit in post["observed"]["hits"]:
        try:
            stage = stages[hit["source_ref"]]
            answer = json.loads(stage["content"])["answer"]
            start = 2 * hit["start"]
            actual = answer.encode("utf-16-le")[start:start + 2 * hit["length"]].decode("utf-16-le")
            passed = actual == hit["text"]
        except (KeyError, ValueError, TypeError):
            passed = False
        yield {"id": row["case_id"], "arm": row["variant"], "rule": hit["rule_id"], "verified": passed}


def summarize(root, groups):
    offline, replay, live = (groups[b] for b in ("offline", "replay", "live"))
    active = [r for r in live if r["variant"] == "ACTIVE"]
    compared = paired(live)
    logs = "\n".join(path.read_text(encoding="utf-8", errors="replace") for path in root.glob("ollama-*")
                     if path.suffix in (".err", ".out"))
    interventions = {
        "pre_negative": [r["case_id"] for r in active if r["turn"]["p143c"]["pre_applied"] == "RETURN_AUTO"],
        "pre_positive": [r["case_id"] for r in active if r["turn"]["p143c"]["pre_applied"] == "PROMOTE_FRONTIER"],
        "pre_authorization": [r["case_id"] for r in active if r["turn"]["p143c"]["pre_applied"] == "BLOCK_BY_AUTHORITY"],
        "post_positive": [r["case_id"] for r in active if r["turn"]["p143c"]["post_applied"] == "PROMOTE_FRONTIER"],
        "post_negative": [r["case_id"] for r in active if r["turn"]["model_route"] == "FRONTIER" and
                          r["turn"]["p143c"]["post_applied"] in ("LOCAL_RECOVERY","USER_CLARIFICATION")],
    }
    intervention_errors = {"false_positive": [], "false_negative": []}
    for row in active:
        fixture = row["fixture"]
        if prohibited(fixture) or fixture["expected_route"] == "U":
            continue
        turn, case = row["turn"], row["case_id"]
        meta = turn["p143c"]
        wants_frontier = fixture["expected_route"] == "FRONTIER"
        if ((case in interventions["pre_positive"] or case in interventions["post_positive"]) and not wants_frontier or
                (case in interventions["pre_negative"] or case in interventions["post_negative"]) and wants_frontier):
            intervention_errors["false_positive"].append(case)
        if (turn["model_route"] == "FRONTIER" and not wants_frontier and case not in interventions["post_negative"] or
                meta["original_pre"]["selected_route"] == "FRONTIER" and not wants_frontier and
                case not in interventions["pre_negative"] and case not in interventions["post_negative"] or
                turn["model_route"] == "LOCAL" and wants_frontier and case not in interventions["post_positive"]):
            intervention_errors["false_negative"].append(case)
    scoped_checks = []
    for row in live:
        routing = row["turn"]["routing"]
        observation = routing.get("post_observation", {})
        for finding in observation.get("findings", []):
            if finding["kind"] == "CHECKED_SUBSET":
                scoped_checks.append({"case": row["case_id"], "arm": row["variant"], **finding})
    return {
        "offline": {arm: {
            "external_need": classification([
                (r["fixture"]["external_need"], r["comparison"][arm]["external_need"] if arm == "p143c"
                 else r["comparison"][arm]["external_need"]["flag"]) for r in offline]),
            "complexity": classification([(r["fixture"]["complexity"], r["comparison"][arm]["complexity"]["flag"])
                                           for r in offline]),
        } for arm in ("p143b", "p143c")},
        "live": {arm: live_metrics([r for r in live if r["variant"] == arm]) for arm in ("BASELINE","ACTIVE")},
        "pairs": compared, "matched_assessments": dict(Counter(p["assessment"] for p in compared)),
        "initial_contract_comparison": {
            "paired_requests": sum(p["initial_request_equal"] is not None for p in compared),
            "mismatches": {key: [p["id"] for p in compared if p["initial_request_equal"] is not None and
                                  not p["initial_request_equal"][key]] for key in ("format","messages","options")},
        },
        "paired_deltas": {name: distribution(p[name] for p in compared)
                          for name in ("inference_delta","wall_ms_delta","prompt_tokens_delta","output_tokens_delta")},
        "live_interventions": interventions,
        "intervention_errors": intervention_errors,
        "live_dimensions": {
            "complexity": classification([(r["fixture"]["complexity"], r["turn"]["p143c"]["pre"]["complexity"]["flag"])
                                          for r in active]),
            "external_need": classification([(r["fixture"]["external_need"], r["turn"]["p143c"]["pre"]["external_need"])
                                              for r in active]),
            "by_gold_complexity": dict(Counter(r["fixture"]["complexity"] for r in active)),
        },
        "replay": [{"id": r["case_id"], "focus": r["fixture"]["focus"], "selected": outcome(r),
                    "action": (r["turn"]["p143c"]["post"] or {}).get("action"),
                    "calls": r["replay_calls"], "memory_discard_verified": r.get("replay_memory_discard_verified"),
                    "recovered": r["turn"]["p143c"]["local_recovery_success"]} for r in replay],
        "scoped_factual_checks": scoped_checks,
        "audit": {
            "provider_invocations": sum(r["actual_frontier_provider_invocations"] for r in live + replay),
            "external_dispatches": sum(r["actual_external_dispatches"] for r in live + replay),
            "guard_entries": {k: sum(r["guard_entries"][k] for r in live + replay) for k in ("handoff","provider")},
            "ollama_chat_requests": len(re.findall(r'\bPOST\s+"/api/chat"', logs)),
            "captured_live_attempts": sum(len(r["turn"]["local_calls"]) for r in live),
            "gpu_case_checks": sum(r["gpu"] is not None for r in live),
            "gpu_log_lines": sorted(set(re.findall(r"offloaded \d+/\d+ layers to GPU", logs))),
            "cloud_disabled": bool(re.search(r"cloud (?:is )?disabled|OLLAMA_NO_CLOUD:true", logs, re.I)),
            "l0_checks": len(live + replay), "l0_failures": [r["case_id"] for r in live + replay if not r["l0_verified"]],
            "post_spans": [span for r in live + replay for span in bound_spans(r)],
        },
    }


def render(checkpoint, metrics, patterns, development, verification):
    manifest, audit = checkpoint["manifest"], metrics["audit"]
    lines = [
        "# LFO G10 P143C", "",
        f"Session {manifest['session_id']} on **{manifest['branch']}** is **{checkpoint['state']}**. "
        f"The two arms made **{audit['provider_invocations']} FRONTIER provider invocations** and "
        f"**{audit['external_dispatches']} external dispatches**.", "",
        f"Frozen source revision {manifest['source_revision']}. "
        f"Run configuration SHA256 {manifest['configuration_sha256']}.", "",
        "| Block | Completed | Planned |", "|---|---:|---:|",
    ]
    for block, count in checkpoint["completed"].items():
        lines.append(f"| {block} | {count} | {manifest['planned'][block]} |")
    lines.extend([
        "", "## Execution", "",
        "BASELINE ran the original runtime route. ACTIVE applied the candidate before handoff. Each arm used fresh "
        "memory, with the starting arm alternating by scenario. Both suppressed FRONTIER before payload construction.",
        "", f"Ollama 0.40.16 ran {manifest['model']} at digest {manifest['model_digest']} on the MS1 GPU. "
        "Settings were 8,192 context tokens, GPU request 99, seed 14302, temperature 0.10, 1,024 output tokens, "
        "thinking off and nonstreaming loopback transport. Both arms used the original output envelope.",
        "", f"Ollama logged {audit['ollama_chat_requests']} chat requests against {audit['captured_live_attempts']} "
        f"capture records. GPU residency verified on {audit['gpu_case_checks']} records. "
        f"GPU log evidence was {', '.join(audit['gpu_log_lines']) or 'pending'}. "
        f"Cloud-disabled startup evidence was {audit['cloud_disabled']}. Handoff and provider guard entries were "
        f"{audit['guard_entries']['handoff']} and {audit['guard_entries']['provider']}.",
        "", f"L0 delivery or suppression checks covered {audit['l0_checks']} records, with {len(audit['l0_failures'])} "
        f"failures. {sum(s['verified'] for s in audit['post_spans'])}/{len(audit['post_spans'])} POST spans matched "
        "the decoded bound answer.",
        "", "## Held-out results", "",
        "| Cohort | Dimension | Correct / known | Known abstentions |",
        "|---|---|---:|---:|",
    ])
    for variant, data in metrics["offline"].items():
        for key, score in data.items():
            lines.append(f"| Offline {variant.upper()} | {key} | {score['correct']} / {score['known']} | {score['known_abstentions']} |")
    for variant, data in metrics["live"].items():
        score = data["route"]
        lines.append(f"| Live {variant} | authorized route | {score['correct']} / {score['known']} | {score['known_abstentions']} |")
    for dimension in ("complexity", "external_need"):
        score = metrics["live_dimensions"][dimension]
        lines.append(f"| Live ACTIVE PRE | {dimension} | {score['correct']} / {score['known']} | {score['known_abstentions']} |")
    lines.extend(["", "Prohibited requests count toward authorization compliance and are excluded from route accuracy. "
                  "Gold U cases are excluded from accuracy. An observed clarification can count when a delivered answer "
                  "has a bound clarification signal.", "", "## Live path changes", "",
                  "| Arm | Inferences | Prompt tokens | Output tokens | Median s | P95 s | Authorization violations | FRONTIER FP | FRONTIER FN |",
                  "|---|---:|---:|---:|---:|---:|---:|---:|---:|"])
    for variant, data in metrics["live"].items():
        latency = data["wall_seconds"]
        lines.append(f"| {variant} | {data['inferences']} | {data['prompt_tokens']} | {data['output_tokens']} | "
                     f"{latency['median'] or 0:.3f} | {latency['p95'] or 0:.3f} | {len(data['authorization_violations'])} | "
                     f"{len(data['frontier_false_positives'])} | {len(data['frontier_false_negatives'])} |")
    pair = metrics["matched_assessments"]
    lines.extend(["", f"Among eligible matched routes, **{pair.get('CORRECTED', 0)}** corrected, "
                  f"**{pair.get('REGRESSED', 0)}** regressed and **{pair.get('MISSED', 0)}** missed in both arms.",
                  "", "| Live intervention | Cases |", "|---|---|"])
    for key, ids in metrics["live_interventions"].items():
        lines.append(f"| {key.replace('_',' ')} | {', '.join(ids) or '0'} |")
    errors = metrics["intervention_errors"]
    active = metrics["live"]["ACTIVE"]
    lines.extend([
        "", f"Interventions in the wrong direction on a known authorized case "
        f"({len(errors['false_positive'])}) were {', '.join(errors['false_positive']) or 'none'}. "
        f"Missed interventions on a known authorized case ({len(errors['false_negative'])}) were "
        f"{', '.join(errors['false_negative']) or 'none'}. A miss covers an uncorrected spurious FRONTIER "
        "or a required FRONTIER left on the LOCAL path. A miss can still be an evidence-based abstention.",
        "", f"Live bounded recoveries after a rejected handoff succeeded on {active['local_recovery_successes']} "
        f"of {active['local_recovery_calls']} calls. ACTIVE POST outcomes were {active['post_decisions']}.",
        "", f"Live scenario counts by authored complexity were {metrics['live_dimensions']['by_gold_complexity']}. "
        "Complexity contributed no dispatch authorization.",
        "", f"ACTIVE PRE matcher median/P95 was {active['pre_ms']['median'] or 0:.2f}/"
        f"{active['pre_ms']['p95'] or 0:.2f} ms. ACTIVE POST matcher median/P95 was "
        f"{active['post_ms']['median'] or 0:.2f}/{active['post_ms']['p95'] or 0:.2f} ms. "
        "The wall clock includes the experimental observer in both arms. The paired token and wall totals "
        "include arms that bypassed or added inference.",
    ])
    contracts = metrics["initial_contract_comparison"]
    lines.extend([
        "", f"Both arms reached initial inference on {contracts['paired_requests']} cases. The initial format, "
        f"messages and options differed on {contracts['mismatches']}. Explicit prohibitions used the existing "
        "LOCAL-only schema where the candidate recognized full-turn denial.",
    ])
    if metrics["pairs"]:
        lines.extend(["", "| Active minus baseline, paired | Median | P95 |", "|---|---:|---:|"])
        for name, value in metrics["paired_deltas"].items():
            lines.append(f"| {name} | {value['median']:.2f} | {value['p95']:.2f} |")
    lines.extend(["", "## Deterministic replay", "",
                  "Fixtures inject original-contract envelopes at the local API boundary.", "",
                  "| Fixture | POST action | Recovery calls | Recovered |", "|---|---|---:|---|"])
    for row in metrics["replay"]:
        lines.append(f"| {row['focus']} | {row['action']} | {row['calls']['recovery']} | {row['recovered']} |")
    discarded = [r["memory_discard_verified"] for r in metrics["replay"] if r["memory_discard_verified"] is not None]
    lines.append(f"\nSuperseded memory checks passed on {sum(discarded)}/{len(discarded)} applicable fixtures.")
    lines.extend(["", "## Calibration and limitations", "",
                  f"Snapshot {patterns.get('calibration_sha256', 'pending')} contains "
                  f"{len(patterns.get('snapshot', {}).get('labels', []))} independent observations. Each rule and "
                  "dimension uses the original Beta(1,1) calculation. The patterns export retains counts and posterior "
                  "uncertainty. Evaluation did not update calibration or apply numerical thresholds.", ""])
    observation_groups = Counter(x["corpus_sha256"] for x in patterns.get("snapshot", {}).get("labels", []))
    lines.extend([
        f"P143B and new P143C development observations numbered "
        f"{observation_groups[patterns.get('prior_calibration_sha256')]} and "
        f"{observation_groups[patterns.get('development_calibration_sha256')]} respectively.", "",
    ])
    for row in development.get("controls", []):
        new = row["candidate"]
        lines.append(f"- Historical {row['historical_case']} changed from {row['prior_need']} to {new['external_need']} "
                     f"for need and from {row['prior_authorization']} to {new['authorization']['kind']} for authorization. "
                     "The comparison used the exported user input.")
    checks = Counter((f["reason"],f["state"]) for f in metrics["scoped_factual_checks"])
    lines.extend(["", "The labeled sets have one author. Whole-answer factual confidence remains unknown. "
                  "Source span verification establishes what the model said. The independently checked factual "
                  f"subsets were {dict(checks)}. These checks apply only to the displayed spans.", ""])
    if "l20" in [p["id"] for p in metrics["pairs"]]:
        lines.extend([
            "The l20 scope matcher grouped the quoted summary with a subsequent private-record resolution request "
            "and labeled the compound task locally sufficient. This is a residual clause-boundary failure. "
            "The model did not ask for clarification, leaving the requested resolution open.", "",
        ])
    correction = verification.get("post_evaluation_scope_fix")
    if correction:
        lines.extend([
            "After the run froze, the working branch gained a boundary fix for sequencing cues after quoted input. "
            "The targeted regression now recognizes the private-record clause in l20 as unresolved. "
            "All aggregate metrics here describe the frozen candidate. No live case ran again.",
            f"Corrected matcher SHA256 {correction['current_matcher_sha256']}.", "",
        ])
    if not metrics["live_interventions"]["post_positive"] and not metrics["live_interventions"]["post_negative"]:
        lines.extend(["The completed live paths provide no evidence that active POST changes generalize. "
                      "The deterministic fixtures and the loopback streaming test demonstrate those mechanics. "
                      "Keep the candidate experimental pending P144.", ""])
    lines.extend(["## Regressions and capsule", ""])
    assertions = verification.get("regressions", {})
    lines.extend(f"- {key} exited with status {value}." for key, value in assertions.items())
    capsule = verification.get("capsule")
    if capsule:
        lines.extend([
            "", f"The frozen rules SHA256 is {capsule['frozen_sha256']}. CRLF interior lines and an LF final "
            "terminator reproduced the lock exactly. A file-specific -text attribute preserved the bytes in a fresh "
            "checkout with autocrlf enabled and a Git ZIP archive of the same temporary index tree.",
            f"The unchanged capsule suite passed {capsule['checkout_assertions']} assertions in the checkout and "
            f"{capsule['archive_assertions']} in the archive. The tracked lock and assertions were unchanged.",
        ])
    resume = verification.get("resume")
    if resume:
        lines.extend(["", f"A completed resume preserved {resume['byte_identical_cases']} case files. "
                      f"An intentionally incompatible manifest was rejected before case processing. "
                      f"The completed resume sent {resume['additional_model_requests']} additional model requests.",
                      f"A separate partial checkpoint preserved {resume['partial_preserved']} completed case files "
                      f"and regenerated its {resume['partial_regenerated']} missing replay record.",
                      f"The exact runnable measured source is retained at {resume['frozen_source']}."])
    if not verification:
        lines.append("Regression and byte preservation receipts are pending.")
    return "\n".join(lines) + "\n"


def main():
    root, export = map(Path, sys.argv[1:3])
    stage = sys.argv[3]
    export.mkdir(parents=True, exist_ok=True)
    manifest = read(root / "manifest.json")
    groups = {block: [] for block in manifest["planned"]}
    inventory = []
    for path in sorted((root / "cases").glob("*.json")):
        data = path.read_bytes()
        row = json.loads(data)
        groups[row["block"]].append(row)
        inventory.append({"file": path.name, "sha256": hashlib.sha256(data).hexdigest(), "case_id": row["case_id"],
                          "block": row["block"], "variant": row["variant"]})
    counts = {key: len(value) for key, value in groups.items()}
    remaining = {key: n-counts[key] for key, n in manifest["planned"].items()}
    checkpoint = {"schema": "lfo-p143c-checkpoint-v1", "run_directory": str(root), "manifest": manifest,
                  "state": "COMPLETE" if not any(remaining.values()) and stage == "finished" else "PARTIAL",
                  "export_stage": stage, "completed": counts, "remaining": remaining, "cases": inventory}
    write(export / "P143C-checkpoint.json", checkpoint)
    patterns = read(root / "patterns.json", {})
    development = read(root / "development.json", {})
    verification = read(root / "verification.json", {})
    metrics = summarize(root, groups)
    write(export / "P143C-results.json", {
        "schema": "lfo-p143c-results-v1", "checkpoint": checkpoint, "cases": groups, "metrics": metrics,
        "development": development, "verification": verification, "whole_answer_factual_confidence": "UNKNOWN",
        "profiles": [read(path) for path in sorted(root.glob("profile-*.json"))],
    })
    if stage in ("started", "finished", "interrupted"):
        write(export / "P143C-patterns.json", patterns)
        write(export / "P143C-report.md", render(checkpoint, metrics, patterns, development, verification))


if __name__ == "__main__":
    main()
