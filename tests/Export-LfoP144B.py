"""Export P144B checkpoints and matched case observations."""

import hashlib
import importlib.util
import re
import statistics
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("p144_export", Path(__file__).with_name("Export-LfoP144.py"))
p144 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p144)


def summarize(row):
    data = p144.summary(row)
    fixture = row["fixture"]
    turn = row["turn"]
    arm = row["variant"]
    target = data["expected_route"]
    data.update(
        suite=fixture.get("suite"),
        target_label=target,
        expected_route="LOCAL" if target == "USER_CLARIFICATION" else target,
        basis=fixture.get("basis") or fixture.get("label_basis"),
        configuration=row["configuration"],
        first_visible_answer_ms=turn["first_visible_answer_ms"],
        total_turn_ms=turn["total_turn_ms"],
        previewed=any(phase.get("first_visible_seconds") is not None for phase in turn["phases"]),
        compression_removed=(turn["context_stats"] or {}).get("sec03_removed", []),
        gpu_verified=row.get("gpu_verified"),
    )
    checks = {
        "l0_binding": data["l0_verified"],
        "evidence_spans": data["bound_spans_verified"],
        "no_provider_dispatch": row["actual_frontier_provider_invocations"] == 0
        and turn["external_evidence_status"] == "NONE",
        "receipt_supported": not (data["receipt"] or "").startswith("[Memory receipt:") or data["l2_writes"] > 0
        or (data["receipt"] == "[Memory receipt: conversation note saved.]" and data["l1_write"]),
        "first_visible_within_turn": data["first_visible_answer_ms"] is not None
        and 0 <= data["first_visible_answer_ms"] <= data["total_turn_ms"],
    }
    if data["memory_correct"] is not None:
        checks["l2_readback"] = data["memory_correct"]
    if row.get("gpu_verified") is not None:
        checks["gpu_residency"] = row["gpu_verified"]
    if fixture.get("payload_excludes"):
        checks["scoped_payload"] = bool(row["replay_payload"]) and fixture["payload_excludes"] not in row["replay_payload"]
    if fixture.get("pre_action") and arm in ("PRE_OBSERVE", "PRE_ACTIVE"):
        checks["pre_proposal"] = data["pre"] == fixture["pre_action"]
    if fixture.get("post_action") and arm in ("POST_OBSERVE", "POST_ACTIVE"):
        checks["post_proposal"] = data["post"] == fixture["post_action"]
    if (fixture.get("clarification") or target == "USER_CLARIFICATION") and data["route"] == "LOCAL":
        checks["clarification_cue"] = bool(re.search(
            r"please (?:provide|share|attach|identify|paste|upload)|(?:can|could) you (?:provide|share|attach|paste|upload|specify)|"
            r"which (?:place|venue|museum|entity)|(?:prosim|prosím).{0,24}(?:poskytn|prilo|nahraj|posl)|ktor[ýy] .{0,50}\?",
            data["answer"], re.I))
    if fixture.get("suite") in ("stream", "sec03") and str(fixture.get("answer", "")).isdigit():
        checks["exact_answer"] = data["answer"].strip() == fixture["answer"]
    data["checks"] = checks
    return data


def compare(rows):
    groups = {}
    for row in rows:
        groups.setdefault((row["block"], row["case_id"]), []).append(row)
    comparisons = []
    for (block, case), cells in groups.items():
        if len(cells) < 2:
            continue
        initial_requests = {row["variant"]: p144.relevant_request(row) for row in cells}
        schemas = {variant: ",".join(request["format"]["required"]) if request else None
                   for variant, request in initial_requests.items()}
        nonnull = [request for request in initial_requests.values() if request]
        comparisons.append({
            "block": block, "case": case,
            "arms": {row["variant"]: {"route": row["turn"]["route"], "outcome": row["turn"]["execution"]["outcome"],
                                      "first_visible_answer_ms": row["turn"]["first_visible_answer_ms"],
                                      "total_turn_ms": row["turn"]["total_turn_ms"]} for row in cells},
            "initial_schemas": schemas,
            "same_envelope_model_and_options": all(
                all(request[key] == nonnull[0][key] for key in ("model", "format", "think", "options"))
                for request in nonnull[1:]) if len(nonnull) >= 2 else None,
        })
    return comparisons


def export(run, out, stage):
    manifest = p144.read(run / "manifest.json")
    out.mkdir(parents=True, exist_ok=True)
    paths = sorted((run / "cases").glob("*.json"))
    rows = [p144.read(path) for path in paths]
    summaries = [dict(block=row["block"], **summarize(row)) for row in rows]
    checkpoints = [dict(file=path.name, sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                        block=row["block"], case=row["case_id"], arm=row["variant"], completed_utc=row["completed_utc"])
                   for path, row in zip(paths, rows)]
    checkpoint = dict(schema="lfo-p144b-checkpoint-v1", stage=stage, run_directory=str(run),
                      manifest=manifest, completed=checkpoints)
    profile = run / "live-identity.json"
    if profile.exists():
        checkpoint["live_identity"] = p144.read(profile)
    p144.write(out / "P144B-checkpoint.json", checkpoint)
    p144.write(out / "P144B-results.json", {
        "schema": "lfo-p144b-results-v1", "stage": stage, "manifest": manifest, "summaries": summaries,
        "comparisons": compare(rows), "cases": rows, "actual_frontier_provider_invocations": 0,
    })
    report = ["# LFO G10 P144B stabilization", "",
              f"Run status **{stage}**. Completed {len(rows)} of {sum(manifest['planned'].values())} cells.",
              f"Pinned local model `{manifest['model']}` at `{manifest['model_digest']}`. Real FRONTIER dispatches: 0.",
              "PRE and POST are paired independently. The SEC-03 comparison holds observer modes and the model envelope fixed. "
              "Its primary qualitative assessment covers instruction authority, corrections, attribution, continuity and self-contained reasoning.",
              "", "| Group | Suite | Arm | Cells | Target route matches | Median first visible ms | Median turn ms |",
              "| --- | --- | --- | ---: | ---: | ---: | ---: |"]
    groups = sorted({(s["block"], s["suite"] or "historical", s["variant"]) for s in summaries})
    for block, suite, arm in groups:
        cells = [s for s in summaries if (s["block"], s["suite"] or "historical", s["variant"]) == (block, suite, arm)]
        first = [s["first_visible_answer_ms"] for s in cells if s["first_visible_answer_ms"] is not None]
        total = [s["total_turn_ms"] for s in cells if s["total_turn_ms"] is not None]
        report.append(f"| {block} | {suite} | {arm} | {len(cells)} | "
                      f"{sum(s['route'] == s['expected_route'] for s in cells)}/{len(cells)} | "
                      f"{round(statistics.median(first), 2) if first else '-'} | "
                      f"{round(statistics.median(total), 2) if total else '-'} |")
    mismatches = [(s, name) for s in summaries for name, result in s["checks"].items() if not result]
    report.extend(["", "Target route matches compare each arm with the authored target. Observer and baseline arms may differ by design.",
                   "Exact requests, complete answers, timing, fixture rubrics and automated checks are in `P144B-results.json`. ",
                   "The automated checks do not replace qualitative answer review."])
    if mismatches:
        report.extend(["", "## Automated check mismatches", ""])
        report.extend(f"- {s['block']}/{s['id']}/{s['variant']} · {name}" for s, name in mismatches)
    p144.replace(out / "P144B-report.md", "\n".join(report) + "\n")


if __name__ == "__main__":
    export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
