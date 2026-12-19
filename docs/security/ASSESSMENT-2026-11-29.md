# Historical security assessment — 29 November 2026

[Home](../../README.md#security-and-privacy) · [Security guidance](../../SECURITY.md)

## Security and privacy

### Security assessment — main branch scan (29 November 2026)

An independent automated repository scan using **AI Scan v1.7.8** awarded LFO **grade A — 100/100** on **29 November 2026**.

**Scope note:** the scanner did **not** allow selecting the immutable `v9.7.0` tag directly, so this result reflects a scan of the public repository’s **default `main` branch** at scan time, not a version-attested scan of the exact release tag.

- **Score:** 100/100
- **Grade:** A
- **Scanner version:** v1.7.8
- **Files scanned:** 512
- **Findings:** 0 critical, 0 high, 0 medium, 9 low, 6 informational
- **Checks summary:** 15 passed, 56 not applicable, 1 failed
- **Scan ID:** `PedUqPhTr1tLaOam3maKbJRK`

The low-severity findings are test-fixture/example-file detections (`annotation-plan.json`) rather than live credentials. At scan time, the informational findings included GitHub Actions references pinned by version tag rather than full commit SHA. **Remediation verified on 19 December 2026:** all six workflows identified by AIS-BLD-013 (`g2-p122a`, `g2-p122b`, `g2-p123`, `g2-p128`, `g2-p131`, `g2-p132`) now reference `actions/checkout` by full commit SHA. This is a targeted source check, not a new scan or a complete workflow audit. This automated result is useful as a repository-level signal, but it is **not** a penetration test, formal certification, or complete security evaluation of runtime behavior.

See the [AI Scan report](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK) and the machine-readable [JSON report](https://aiscan.visionedge.sk/api/scans/PedUqPhTr1tLaOam3maKbJRK/report.json).

[![Illustrated AI Scan results: grade A, 100/100 (main branch scan, 512 files)](../../docs/assets/aiscan-100-2026-11-29.webp)](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK)

*Project-generated visual summary based on the 29 November 2026 AI Scan result for the public `main` branch (not an original screenshot). Click the image to open the original report.*

Historical comparison: the repository received A / 98 out of 100 around the v9.6.4 security-hardening release (200 files in the follow-up scan). See [historical security hardening and scan follow-up](../../docs/SECURITY_HARDENING_V964.md).

### Operational security and privacy

Research logging retains raw interactions, traces and memory snapshots. Protect local data. LOCAL routing prevents ordinary frontier escalation; AUTO and FRONTIER can disclose included context to the external provider. Read-only sandboxing is not a privacy or redaction guarantee. Do not publish production logs, credentials or private paths. Review bootstrap source before executing; the wrapper pins the installer but does not attest every downstream binary or model.
