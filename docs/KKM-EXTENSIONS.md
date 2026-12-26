# Service capabilities

The portable core uses the G26 native title, search and read routines. It supplies wikipedia and kiwix. A missing fulltext index cannot be replaced by title hits. Semantic search, Calibre and Bibliotheca require an extended service. Their LFO switches select branches and install nothing. The kit does not include those backends.

LFO accepts the G26 KKM 0.1.0 POST /v0 envelope with request ID, final state, snapshot revision and backend health. Legacy deployments can use explicit endpoint trust under HOST_LAN_VPN as described in [offline setup](OFFLINE-KNOWLEDGE-SETUP.md). The distribution and installed components are independent of LFO.

The optional kkm.locality/1 capability enables HOST_ONLY when the API is on loopback. Return data.scope_contract, data.eligible and data.branches in health, and echo the enforced X-KKM-Scope in top-level locality_scope on every successful response. Invalid or inconsistent declarations fail closed even for trusted legacy origins.

Implement additional branches in the service's knowledge dispatcher. Advertise only installed, eligible branches. Apply scope before opening any catalog content, index, vector store, document or downstream service for the request. Include every dependency in the decision. Recheck storage on read, reject stale revisions and unknown locations and restrict HOST_ONLY to HOST. Report NETWORK for network dependencies. The client relies on an honest, operator-authorized server. The handshake cannot attest remote hardware.

Preserve branch results, nested partial outcomes, no_fulltext and stable locators with edition identity and content hashes. Keep metadata-only records distinct from readable evidence. Never pass private paths or credentials in API results. Test with one enabled branch at a time, a denied store and an unavailable backend before enabling combined searches. No LFO inventory or service management is required.
