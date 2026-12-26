# Offline knowledge for LFO

Already running KKM 0.1.0? Use your existing API directly. Test Connection checks the protocol separately from retrieval authorization. The standalone kit below is optional.

For a legacy service without source-locality enforcement, first confirm that **every** backend and downstream lookup stays within your authorized host, LAN or VPN. If you cannot establish that, leave trust blank. Otherwise select HOST_LAN_VPN and repeat the exact API origin, including scheme and port, in **Trusted legacy endpoint**. Save and test. Trust defaults to empty. A different endpoint does not inherit it. Enter - to revoke it and reassess after deployment or backend changes. Protect the connection against impersonation. This setting records your deployment decision and cannot verify physical storage. It grants no FRONTIER permissions.

HOST_ONLY blocks legacy retrieval even on loopback because a local API can read network storage. The optional kkm.locality/1 capability allows a service to enforce this restriction before opening sources. LFO never retries a failed scope check under a wider scope.

LFO works without KKM. Fresh installs leave Knowledge Retrieval off, the endpoint blank and scope at HOST_ONLY. No service is contacted at startup. For a minimal library, download one Wikipedia ZIM in your language from the [Kiwix Library](https://library.kiwix.org/). Choose a full-text indexed edition for body search. Check its publisher checksum, finish the download and place the intact .zim in a dedicated folder such as Offline Books under your home directory. Keep the corpus out of the LFO checkout.

Follow [KKM installation](KKM-INSTALL.md) on the machine serving the library. On the LFO machine provide Python 3.12 x64 as python.exe on PATH for the standard-library bridge. In /config open Knowledge Retrieval, enter http://127.0.0.1:8097 for a local service and use F8 (t in plain mode) to test compatibility. Save changes. Enable Wikipedia for title candidates and Kiwix for native fulltext, then switch the master on. Try a topic in your edition. A candidate or a passage is retrieval evidence, never independent verification.

HOST_ONLY requires both a loopback API and host storage. For an authorized private endpoint or a local service reading network storage, select HOST_LAN_VPN. Supply the actual private IPv4 address and explicit port, without a path, credentials or query. Use a protected VPN or trusted isolated network. Queries go to that service. LOCAL keeps inference local. FRONTIER and AUTO retain their existing routing and disclosure rules. Scope never grants permission to forward evidence externally.

If Test Connection fails, check the selected interface, firewall, Python and [compatibility contract](KKM-EXTENSIONS.md). A successful connection only checks the API. Missing editions, disabled branches, absent indexes or inaccessible storage can still produce partial results. Disable the master to stop configured lookups.
