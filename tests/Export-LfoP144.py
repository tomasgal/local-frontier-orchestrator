"""Export resumable P144 results and paired comparisons."""

import hashlib
import json
import os
import statistics
import sys
from collections import Counter
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def replace(path, body):
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8", newline="\n") as file:
        file.write(body)
        file.flush()
        os.fsync(file.fileno())
    tmp.replace(path)


def write(path, data):
    replace(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def relevant_request(row):
    return next((json.loads(call["request_json"]) for call in row["local_calls"]
                 if call["phase"] == "local_generation"), None)


def summary(row):
    turn = row["turn"]
    fixture = row["fixture"]
    initial = relevant_request(row)
    live = [call for call in row["local_calls"] if call["transport"] == "LIVE_LOCAL"]
    metacognitive = turn["routing"].get("metacognitive") or {}
    receipt = turn["receipt"]
    attribute = row["readback"]["attribute"]
    spans = []
    sources = {source["stage_id"]: source.get("content", "") for source in turn["stage_sources"]}
    pre = metacognitive.get("pre") or {}
    post = (metacognitive.get("post") or {}).get("observed") or {}
    for hit in list(pre.get("hits", [])) + list(pre.get("hard_gate_evidence", [])) + list(post.get("hits", [])):
        source = fixture["prompt"] if hit["source_ref"] == "user" else sources.get(hit["source_ref"], "")
        span = source.encode("utf-16-le")[2 * hit["start"]:2 * (hit["start"] + hit["length"])]
        spans.append(span.decode("utf-16-le", errors="replace") == hit["text"])
    return {
        "id": fixture["id"], "variant": row["variant"],
        "expected_route": fixture.get("expected_route") or fixture["route"],
        "route": turn["route"], "model_route": turn["model_route"], "outcome": turn["execution"]["outcome"],
        "reason": turn["execution"]["reason"],
        "provider_mode": row["provider_mode"], "payload_constructed": bool(row["replay_payload"]),
        "placement": turn["context_placement"],
        "schema": ",".join(initial["format"]["required"]) if initial else None,
        "final_user_aligned": initial["messages"][-1] == {"role": "user", "content": fixture["prompt"]} if initial else None,
        "live_calls": len(live), "replay_calls": len(row["local_calls"]) - len(live),
        "prompt_tokens": sum((call["response"] or {}).get("prompt_eval_count", 0) or 0 for call in live),
        "output_tokens": sum((call["response"] or {}).get("eval_count", 0) or 0 for call in live),
        "elapsed_ms": row["elapsed_ms"], "initialization_ms": row["initialization"]["wall_ms"],
        "registry": row["initialization"]["registry"], "l0_verified": row["l0_verified"],
        "bound_spans": len(spans), "bound_spans_verified": all(spans),
        "memory_correct": (bool(attribute) and attribute[0]["Value"] == fixture["expected_value"])
                          if "expected_value" in fixture else None,
        "l2_status": receipt["l2_status"], "l2_writes": len(receipt["l2_written"]), "l1_write": receipt["l1_note_appended"],
        "claim_removed": receipt["claim_removed"], "receipt": receipt["storage_message"],
        "external_need": pre.get("external_need"), "complexity": (pre.get("complexity") or {}).get("flag"),
        "pre": pre.get("action"), "post": (metacognitive.get("post") or {}).get("action"),
        "pre_ms": pre.get("matcher_ms"), "post_ms": (metacognitive.get("post") or {}).get("matcher_ms"),
        "answer": turn["answer"],
    }


def compare(rows):
    groups = {}
    for row in rows:
        if row["block"] == "matrix":
            groups.setdefault(row["case_id"], {})[row["variant"]] = row
    result = {}
    for case, variants in groups.items():
        if "A" not in variants:
            continue
        baseline = relevant_request(variants["A"])
        result[case] = {}
        for variant, row in variants.items():
            initial = relevant_request(row)
            result[case][variant] = {
                "baseline_initial": bool(baseline), "variant_initial": bool(initial),
                "fields_differ": [key for key in baseline if baseline[key] != initial[key]]
                                 if baseline and initial else None,
            }
    return result


def med(rows, key):
    values = [row[key] for row in rows if row.get(key) is not None]
    return round(statistics.median(values), 2) if values else None


def export(run, out, stage):
    out.mkdir(parents=True, exist_ok=True)
    manifest = read(run / "manifest.json")
    paths = sorted((run / "cases").glob("*.json"))
    rows = [read(path) for path in paths]
    counts = Counter(row["block"] for row in rows)
    checkpoint = {
        "schema": "lfo-p144-checkpoint-v1", "state": stage, "run_directory": str(run),
        "manifest": manifest, "completed": dict(counts),
        "cases": [{"file": p.name, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in paths],
    }
    if stage == "interrupted":
        checkpoint["failure"] = read(run / "runner-error.json")
    summaries = {}
    for row in rows:
        summaries.setdefault(row["block"], []).append(summary(row))
    aggregates = {}
    for variant in "ABCDEF":
        subset = [row for row in summaries.get("matrix", []) if row["variant"] == variant]
        aggregates[variant] = {
            "turns": len(subset), "local_calls": sum(r["live_calls"] for r in subset),
            "prompt_tokens": sum(r["prompt_tokens"] for r in subset), "output_tokens": sum(r["output_tokens"] for r in subset),
            "median_wall_ms": med(subset, "elapsed_ms"), "median_init_ms": med(subset, "initialization_ms"),
            "median_pre_ms": med(subset, "pre_ms"), "median_post_ms": med(subset, "post_ms"),
            "route_matches": sum(r["route"] == r["expected_route"] for r in subset),
            "memory_matches": sum(r["memory_correct"] is True for r in subset),
            "memory_evaluated": sum(r["memory_correct"] is not None for r in subset),
        }
    assessments = read(run / "assessment.json") if (run / "assessment.json").exists() else {}
    result = {
        "schema": "lfo-p144-results-v1", "checkpoint": checkpoint, "summary": summaries,
        "matrix_metrics": aggregates, "prompt_schema_comparison": compare(rows),
        "cases": rows, "assessment": assessments,
        "runner_profiles": [read(p) for p in sorted(run.glob("profile-*.json"))],
    }
    write(out / "P144-checkpoint.json", checkpoint)
    write(out / "P144-results.json", result)
    report = [
        "# LFO G10 P144 integration", "",
        f"Run status **{stage}**. Completed {len(rows)} of {sum(manifest['planned'].values())} cases.",
        f"Source {manifest['source_revision']}. Model {manifest['model']} at digest {manifest['model_digest']}.",
        f"Frozen P143C calibration {manifest['calibration_sha256']}.", "",
        "## Integration matrix", "",
        "| Arm | Enabled over shared repaired runtime | Cases | Live calls | Prompt tokens | Output tokens | Median turn ms | Median init ms | Route matches | Memory matches |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    policies = ("Baseline", "G2", "SEC-03", "G2 + SEC-03", "G2 + PRE ACTIVE + POST OBSERVE",
                "G2 + SEC-03 + PRE ACTIVE + POST OBSERVE")
    for (variant, stats), policy in zip(aggregates.items(), policies):
        report.append(f"| {variant} | {policy} | {stats['turns']} | {stats['local_calls']} | {stats['prompt_tokens']} | "
                      f"{stats['output_tokens']} | {stats['median_wall_ms']} | {stats['median_init_ms']} | "
                      f"{stats['route_matches']}/{stats['turns']} | {stats['memory_matches']}/{stats['memory_evaluated']} |")
    if assessments.get("report_markdown"):
        report.extend(["", assessments["report_markdown"].strip()])
    replace(out / "P144-report.md", "\n".join(report) + "\n")


if __name__ == "__main__":
    export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
