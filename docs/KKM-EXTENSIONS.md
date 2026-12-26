# Service capabilities

The portable core uses the G26 native title, search and read routines. It supplies wikipedia and kiwix. A missing fulltext index cannot be replaced by title hits. Semantic search, Calibre and Bibliotheca require an extended service. Their LFO switches select branches and install nothing. The kit does not include those backends.

For an extended service retain the KKM 0.1.0 POST /v0 envelope, request ID, final state and snapshot revision. Before accepting queries, implement /v0/health with service KKM, catalog ok, snapshot_revision, scope_contract kkm.locality/1, locality_scope matching X-KKM-Scope, eligible count and branches for that scope. A legacy service without locality proof is incompatible even on loopback. Keep the previous service untouched while testing a compatible instance on a different port.

Implement additional branches in the service's knowledge dispatcher. Advertise only installed, eligible branches. Apply scope before opening any catalog content, index, vector store, document or downstream service for the request. Include every dependency in the decision. Recheck storage on read, reject stale revisions and unknown locations and restrict HOST_ONLY to HOST. Report NETWORK for network dependencies. The client relies on an honest, operator-authorized server. The handshake cannot attest remote hardware.

Preserve branch results, nested partial outcomes, no_fulltext and stable locators with edition identity and content hashes. Keep metadata-only records distinct from readable evidence. Never pass private paths or credentials in API results. Test with one enabled branch at a time, a denied store and an unavailable backend before enabling combined searches. No LFO inventory or service management is required.
