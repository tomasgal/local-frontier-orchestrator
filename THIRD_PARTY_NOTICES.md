# Third-party components and notices

The LFO software license does not relicense external components. The reference installer retrieves or discovers separate runtimes; these are not vendored in the inspected source tree. Consult the license accompanying the actual installed version, including any bundled dependencies.

| Component | Reference version or scope | Upstream license / terms |
|---|---|---|
| Ollama | 0.34.4, or compatible installed runtime | [MIT](https://github.com/ollama/ollama/blob/v0.34.4/LICENSE) |
| OpenAI Codex CLI | Installer source pinned to commit `69231e119bfca0b14453515e97d99688ce1c47c9`; installed CLI version may differ | [Apache-2.0 at installer source revision](https://github.com/openai/codex/blob/69231e119bfca0b14453515e97d99688ce1c47c9/LICENSE); service terms apply separately |
| SurrealDB | 3.3.0, or compatible installed runtime | [Business Source License 1.1](https://github.com/surrealdb/surrealdb/blob/v3.3.0/LICENSE) |
| Windows PowerShell 5.1, .NET Framework, Windows SQLite ABI (`winsqlite3.dll`) | System-provided components | Applicable Microsoft Windows and component terms |
| Python | Separately installed where required | [Python Software Foundation licensing](https://docs.python.org/3/license.html) |
| Language models (including Qwen and Gemma) | Exact model and distribution selected by the operator | Individual model licenses and use terms; model weights are not covered by the LFO license |
| External inference and web services | Operator-selected providers, including OpenAI and DeepSeek | Applicable provider agreements and service terms |
| GitHub Actions | Independently referenced workflow dependencies | License of each pinned upstream action |
| External corpus content, literary editions and illustrations | Case-study materials and optional knowledge sources | Original terms; see [case-studies/RIGHTS.md](case-studies/RIGHTS.md) |
| Third-party service screenshots | `docs/assets/aiscan-*.webp` | Excluded from the LFO license; no new reuse permission asserted |

**SurrealDB restriction.** The referenced 3.3.0 license permits use subject to its Additional Use Grant, which excludes use as a defined Database Service. It specifies a change date of 2030-01-01 and Apache-2.0 as the change license, subject to the upstream license's terms. SurrealDB is not itself currently Apache-2.0 under that license. LFO's Apache-2.0 grant does not remove this restriction. Review upstream terms before offering database functionality to third parties or redistributing an integrated bundle.

This is a dependency and rights notice for the inspected source architecture, not a complete transitive software bill of materials, a model-license audit or a clearance of all historical release artifacts. Redistributors are responsible for applicable notices and terms of any external components they include.
