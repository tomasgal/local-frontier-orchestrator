# LFO agent instructions

Scope: all work in this repository. These instructions apply to human-assisted
and automated coding, including research workflows, installers, runtime changes,
documentation and releases. Apply the relevant rules during construction, not
merely after a scanner reports a finding.

## 1. Preventive engineering

- Read the actual affected code, documented contracts and existing tests before
  editing. Use small, coherent, literal patches; never pass generated source
  through interpreted replacement strings. Preserve unrelated changes, encoding,
  and line endings.
- The supported reference runtime is Windows PowerShell 5.1 / .NET Framework.
  Do not assume PowerShell 7 or another platform behaves identically. Use explicit
  data flow, scope, process exit-code contracts and resource ownership.
- Prefer implementation in an executable target checkout, using the existing
  tests during development. Distinguish an unexecuted patch from an accepted
  implementation. Do not treat successful CI as proof of live acceptance.
- Fix the mechanism that creates a defect. Do not introduce redundant CI jobs,
  scanners or mandatory post-hoc gates by default.

## 2. Supply-chain security — mandatory for every workflow

- Pin every external GitHub Action and external reusable workflow to a reviewed
  full 40-character commit SHA, including GitHub-maintained actions. A version
  tag or branch is not an immutable reference. Keep a version comment for
  maintainability. Verify upstream provenance and runtime compatibility before
  changing a pin; never invent a SHA.
- For checkout, the established v9.6.4 reference is
  `actions/checkout@df4cb1c069e1874edd31b4311f1884172cec0e10` (v6.0.3).
  Reuse the project's reviewed pin when compatible. Upgrade intentionally rather
  than automatically using a moving tag.
- Declare least-privilege token permissions explicitly. Ordinary source/test
  workflows require only `contents: read`. Publication workflows may have
  narrowly scoped write permissions where actually necessary and documented.
  Do not grant blanket write access or weaken an existing permission boundary.
- Set checkout `persist-credentials: false` unless an actual authenticated
  Git operation requires a documented exception. Prefer explicit, scoped
  authentication for that operation.
- Example for an ordinary Windows test workflow:

  ```yaml
  permissions:
    contents: read
  jobs:
    contracts:
      runs-on: windows-latest
      steps:
        - uses: actions/checkout@df4cb1c069e1874edd31b4311f1884172cec0e10 # v6.0.3
          with:
            persist-credentials: false
  ```

- Preserve the existing trigger and acceptance contracts unless the task
  specifically requires a change. Do not enable release publishing as a side
  effect of routine CI maintenance.

## 3. Bootstrap and dependency integrity

- Preserve the v9.6.4 Codex installer guard: obtain the installer from a
  reviewed upstream commit, verify its expected SHA-256 before execution,
  fail closed on mismatch, and clean up temporary files.
- When updating the installer, review the upstream source and intentionally
  update the pinned commit and expected digest together. Never silently fall
  back to a floating endpoint, execute an unverified replacement, or suppress
  integrity failures.
- Pin reproducibility-sensitive dependencies and research inputs to verified
  versions or hashes as appropriate. Use verified mirrors only when their
  provenance and integrity are preserved. Avoid claiming downstream binaries,
  models or bootstrap entrypoints are attested merely because one installer
  script is hash-verified.
- See [security hardening notes](docs/SECURITY_HARDENING_V964.md) and
  [v9.7.0 bootstrap documentation](docs/BOOTSTRAP_V9.7.0.md).

## 4. Secrets and research-data boundaries

- Never commit, disclose, log or echo real credentials, API tokens, private keys,
  authentication state, production memory/logs or private deployment paths.
  Use the established local credential and authenticated client mechanisms.
  Use synthetic, isolated data for tests.
- Known AI Scan rule AIS-SEC-039 findings in
  `tests/fixtures/l4-a1-observatory/annotation-plan.json` and
  `tests/fixtures/l4-r2-seed/annotation-plan.json` are nine verified
  `related_key` references to fixture `key` entries, not credentials.
  Preserve these semantic references and test contracts. Do not rename or
  delete them merely to satisfy a generic scanner. This triage is restricted
  to the nine verified findings; investigate new or changed findings separately.
- If an actual exposed secret is discovered, stop publishing it, inform the
  maintainer without reproducing the value, and arrange revocation/rotation.
  Do not rewrite public history or rotate credentials without authorization.
- Preserve intentional research logging and provenance defaults; L0 and trace
  logs can contain raw interactions and memory snapshots. Protect local data
  and keep it out of public artifacts. `/clear` is an epoch change, not secure
  deletion. Changes to retention, encryption, disclosure or research defaults
  require an explicit design decision, not a scanner-driven silent change.

## 5. Runtime trust and authority boundaries

- Preserve the explicit LOCAL routing boundary and the bounded read-only
  frontier invocation. AUTO/FRONTIER can transmit included context to an
  external provider; read-only execution is not a confidentiality guarantee.
- Keep untrusted prompt, model and retrieved text as data. Do not interpolate
  such text into executable shell commands; preserve the delegated prompt
  transport via stdin and existing sandbox/credential boundaries.
- Preserve the separation of L0–L4 evidence, memory and provisional findings,
  and the accepted G2 runtime admission constraints. Do not promote provisional
  epistemic findings into authoritative L2 facts automatically or bypass the
  intended LOCAL/OBSERVE defaults. Changes to these policies require explicit
  authorization and the relevant research/runtime acceptance.
- Do not silently expand service permissions, access, routing or external data
  disclosure under a security-maintenance task.

## 6. Audit evidence and maintenance

The [29 November 2026 AI Scan report](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK)
(AI Scan v1.7.8, public default branch, 512 files) reports A / 100 out of 100,
rounded from 99.53; 9 low findings, 6 informational notes, 15 passed checks,
56 not applicable and 1 failed. Unverified or blocked checks do not reduce
the score. The verdict is GO with conditions. This is repository-scan evidence,
not a commit-attested scan of the immutable v9.7.0 tag, penetration test,
certification, or complete evaluation of LFO's PowerShell/AI runtime.

- AIS-BLD-013 identifies mutable checkout tags in six research workflows:
  `g2-p122a.yml`, `g2-p122b.yml`, `g2-p123.yml`, `g2-p128.yml`,
  `g2-p131.yml`, and `g2-p132.yml` under `.github/workflows/`.
  Remediation verified on 2026-12-19: all six named workflows reference
  `actions/checkout` by full commit SHA. This is a targeted source check, not
  a new scan or a complete workflow audit. Continue to apply section 2 to
  all workflows; the historical score does not waive actionable findings.
- Evaluate actual findings and their applicability; do not optimize for the
  displayed score. Do not claim that a check passed if it was not performed.
- Use relevant existing tests and targeted manual security QA as appropriate.
  Additional automated security scanning or always-on CI gates require a
  separate justified decision; do not add them simply because of this report.
- Preserve immutable release tags and historical evidence. Keep security
  claims tied to the actually inspected source/ref, date and coverage.
  Update security documentation when an authorized change alters a security
  contract. Do not publish private context or deployment data.

Historical baseline: [v9.6.4 security hardening](docs/SECURITY_HARDENING_V964.md).
Current release scope: [v9.7.0 release notes](docs/RELEASE_V9.7.0.md).
