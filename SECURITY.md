# Security and privacy

[Home](README.md#security-and-privacy) · [Historical assessment and remediation](docs/security/ASSESSMENT-2026-11-29.md)

## Operational boundaries

- LOCAL routing prevents ordinary frontier escalation; AUTO and FRONTIER can transmit included context to external services. Read-only execution is not a confidentiality guarantee.
- Protect raw interactions, traces and local memory snapshots. Do not publish production logs or credentials. `/clear` is not secure deletion.
- Review version-pinned bootstrap sources and verify checksums. Pinning the installer does not attest every downstream binary or model.
- Maintain least-privilege workflow permissions and full commit-SHA action pins; do not weaken ACLs or credential isolation.
- Report security concerns without disclosing secrets or exploit details publicly. If private vulnerability reporting is available on GitHub, use it; otherwise request a private reporting channel before sharing sensitive details. No formal response-time commitment is stated here.

See [agent engineering and security rules](AGENTS.md), [historical security hardening](docs/SECURITY_HARDENING_V964.md) and [memory and logging](docs/MEMORY_AND_LOGGING.md). The historical scan is not a certification or guarantee of runtime security.
