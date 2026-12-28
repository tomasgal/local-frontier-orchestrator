# LFO v9.7.4.2

LFO now uses offline knowledge when the question calls for it. The planner can switch to another authorized source when a lookup stalls. Initial model loading has a separate bounded allowance. Planner diagnostics distinguish transport failures, timeouts, invalid plans and model errors.

The model can paraphrase, combine evidence, compare findings and explain inferences in the user's language. LFO displays source excerpts separately and marks answers without supporting retrieval as unverified. The runtime contract remains **v9.7.4**.

## Acceptance and known limitations

Manual acceptance on MS1 with the 35B UMA model confirmed selective KKM use, adaptive fallback, cold start and evidence-based synthesis. Live 4B acceptance and a complete installation migration of this distribution have not been performed.

Source selection can still admit tangential passages or miss useful ones. Coverage estimates can merge or overlook individual attributes. Cold starts and multi-source retrieval can still take time. Check the cited passages for important conclusions.

## Pinned installation

Use 64-bit Windows PowerShell 5.1. Choose CPU or GPU for the reference 4B model, or UMA for the existing compatible native Ollama installation and 35B model store. Close LFO sessions before upgrading. Keep the same device profile. Use the installer and ZIP attached to this release together. The GitHub-generated source archives do not replace the runtime ZIP.

The previously verified migration sequence is **v9.7.2 ? v9.7.3.2 ? v9.7.3.3 ? v9.7.4 ? v9.7.4.1**. Start at the installed version and use the destination wrapper at each step. The new **v9.7.4.1 ? v9.7.4.2** step requires the pinned v9.7.4.1 source. It preserves configuration, model bindings, credentials and memory in place.

The bootstrap uses native PowerShell and Robocopy, targets the SurrealDB process bound to the installation datastore, and retains the original app once for rollback. The L4 recording check recognizes the main loop inside try/finally. The updated development wrapper for the earlier v9.7.4 step accepts either PSD1 quotation style. Published older assets remain unchanged.

## Configuration and credentials

KKM is optional and requires a separately configured endpoint. HOST_ONLY is the default. HOST_LAN_VPN can send search terms to authorized network sources. FRONTIER and AUTO can transmit context externally. Preserve the existing Windows account, credential files and data paths.

## Verification and rollback

Run `/version` in LFO. Check release v9.7.4.2, contract v9.7.4, source and profile. Verify the configured model and memory before resuming work.

For a manual rollback, close LFO and stop only the database bound to this installation. Keep the reported rollback directory private. Restore `original-app` as `app` together with the matching `launch` and `config` directories, including the install record. Keep the current data directory. Reconcile any subsequent settings and credential changes. Restoring older data would lose later memory writes.
