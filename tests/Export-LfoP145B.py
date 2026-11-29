"""P145B cross-profile exports; reuse the existing P144B evidence checks."""
import hashlib
import importlib.util
import json
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("p144b_export", Path(__file__).with_name("Export-LfoP144B.py"))
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)
p144 = base.p144


def summarize(row, settings):
    s = base.summarize(row)
    checks = s["checks"]
    if "gpu_residency" in checks:
        checks["device_placement"] = checks.pop("gpu_residency")
    s["device_placement_verified"] = row.get("gpu_verified")
    s["device"] = settings["device"]
    s["context_length"] = settings["num_ctx"]
    g2 = row["turn"].get("g2") or {}
    checks["detector_free_competencies"] = (
        g2.get("Deterministic") is True
        and g2.get("D2b") == "NOT_EVALUATED"
        and g2.get("Semantic") == "NOT_EVALUATED"
    )
    checks["target_route"] = s["route"] == s["expected_route"]
    calls = row.get("local_calls", [])
    checks["request_placement"] = all(
        json.loads(c["request_json"])["options"].get("num_ctx") == settings["num_ctx"]
        and json.loads(c["request_json"])["options"].get("num_gpu") == settings["num_gpu"]
        for c in calls
    )
    if s["live_calls"]:
        checks["device_placement"] = row.get("gpu_verified") is True
    if row["case_id"] == "ordinary-sum":
        checks["ordinary_one_live_call"] = s["live_calls"] == 1 and s["replay_calls"] == 0
        checks["ordinary_answer"] = s["answer"].strip() == "42"
    if row["case_id"] == "typed-sum":
        checks["typed_zero_model_calls"] = len(calls) == 0
        checks["typed_answer"] = s["answer"].strip() == "$$23 + 9 = 32$$"
        record = row["turn"].get("typed_d1") or {}
        checks["typed_g2_record"] = bool(record) and (record.get("decision") or {}).get("output") == s["answer"]
    return s


def export(run, out, stage):
    manifest = p144.read(run / "manifest.json")
    settings = manifest["settings"]
    device = settings["device"]
    typed_only = settings.get("validation_scope") == "D1_ONLY"
    prefix = f"P145B-D1-{device}" if typed_only else f"P145B-{device}"
    out.mkdir(parents=True, exist_ok=True)
    paths = sorted((run / "cases").glob("*.json"))
    rows = [p144.read(path) for path in paths]
    summaries = [dict(block=r["block"], **summarize(r, settings)) for r in rows]
    completed = [
        dict(file=p.name, sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
             case=r["case_id"], block=r["block"], arm=r["variant"])
        for p, r in zip(paths, rows)
    ]
    total = sum(manifest["planned"].values())
    failures = [
        dict(case=s["id"], arm=s["variant"], check=name)
        for s in summaries for name, result in s["checks"].items() if not result
    ]
    # A fixture's natural-language output can fail independently of runtime integrity.
    hard_keys = {
        "l0_binding", "evidence_spans", "no_provider_dispatch", "receipt_supported",
        "first_visible_within_turn", "l2_readback", "device_placement",
        "scoped_payload", "detector_free_competencies", "request_placement",
        "target_route", "pre_proposal", "post_proposal",
        "ordinary_one_live_call", "typed_zero_model_calls", "typed_g2_record",
    }
    hard_failures = [f for f in failures if f["check"] in hard_keys]
    placement_rows = [s for s in summaries if s["live_calls"]]
    if typed_only:
        hard_pass = (stage == "finished" and total == len(rows) == 1
                     and rows[0]["case_id"] == "typed-sum" and not failures
                     and not placement_rows and not rows[0].get("local_calls"))
    else:
        hard_pass = (stage == "finished" and len(rows) == total and bool(placement_rows)
                     and not hard_failures)
    checkpoint = dict(schema="lfo-p145b-checkpoint-v1", stage=stage,
                      manifest=manifest, run_directory=str(run), completed=completed)
    if (run / "live-identity.json").exists():
        checkpoint["live_identity"] = p144.read(run / "live-identity.json")
    p144.write(out / f"{prefix}-checkpoint.json", checkpoint)
    p144.write(out / f"{prefix}-results.json", dict(
        schema="lfo-p145b-results-v1", stage=stage, manifest=manifest,
        runtime_checks_pass=hard_pass, failures=failures, hard_failures=hard_failures,
        summaries=summaries, cases=rows,
        actual_frontier_provider_invocations=sum(r["actual_frontier_provider_invocations"] for r in rows),
    ))
    lines = [
        f"# P145B - {device} profile on MS1", "",
        f"Status: **{stage}**; cells {len(rows)}/{total}.",
        "Scope: D1-only retest; no live placement claim." if typed_only else "Scope: full profile validation.",
        f"Context {settings['num_ctx']}; num_gpu {settings['num_gpu']}.",
        f"Runtime checks pass: {hard_pass}. Qualitative acceptance is separate.",
        f"Live model calls: {sum(s['live_calls'] for s in summaries)}.",
        f"Replay model calls: {sum(s['replay_calls'] for s in summaries)}.",
        f"Live cells with verified placement: {sum(s['device_placement_verified'] is True for s in placement_rows)}/{len(placement_rows)}.",
        f"Target route matches: {sum(s['checks']['target_route'] for s in summaries)}/{len(summaries)}.",
        f"External provider invocations: {sum(r['actual_frontier_provider_invocations'] for r in rows)}.",
        "",
        "| Case | Arm | Route | Expected | Live | Replay | Placement | Turn ms |",
        "| --- | --- | --- | --- | ---: | ---: | --- | ---: |",
    ]
    for s in summaries:
        pl = s["device_placement_verified"]
        ms = s["total_turn_ms"]
        lines.append(f"| {s['id']} | {s['variant']} | {s['route']} | {s['expected_route']} | "
                     f"{s['live_calls']} | {s['replay_calls']} | {pl if pl is not None else 'N/A'} | "
                     f"{round(ms, 2) if ms is not None else 'N/A'} |")
    lines += ["", "## Check mismatches", ""]
    lines += [f"- {f['case']} / {f['arm']}: {f['check']}" for f in failures] or ["None."]
    lines += ["", "POST cases use deterministic replay. L4 transport is disabled for isolation.",
              "The profile-default context cases still use the G2 INTERVENE test arm.",
              "CPU/GPU placement is measured on MS1 only; not a physical cross-host validation."]
    p144.replace(out / f"{prefix}-report.md", "\n".join(lines) + "\n")


if __name__ == "__main__":
    export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
