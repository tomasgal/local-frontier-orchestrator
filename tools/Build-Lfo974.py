"""Create the runtime archive from exact committed blobs, independent of checkout EOLs."""
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import sys
from zipfile import ZipFile, ZipInfo

source, dest = sys.argv[1:]
if not re.fullmatch('[0-9a-f]{40}', source):
    raise SystemExit('Expected full source commit')
# Explicit runtime inputs only. The installer invokes the L4 recording pair below.
paths = ['knowledge/lfo-self-manifest.json', 'schema/L4Observations.surql',
         'schema/p143-routing-register-v1.sql', 'schema/p143b-routing-calibration-v1.sql',
         'LICENSE', 'NOTICE', 'LICENSING.md', 'THIRD_PARTY_NOTICES.md',
         'LFO.ps1', 'lfo-config.ps1', 'lfo-config.cmd', 'shi.ps1', 'install/Install-LFO.ps1',
         'tests/Test-LfoL4Recording.ps1', 'tests/Invoke-LfoL4I1Walkthrough.ps1',
         'docs/OFFLINE-KNOWLEDGE-SETUP.md', 'docs/KKM-EXTENSIONS.md', 'docs/KKM-INSTALL.md']
paths += ["src/" + name for name in """
epistemic/ConfirmationSeeking.ps1 epistemic/ResponseStance.ps1 epistemic/VerificationClaim.ps1
ikhwan/provider_bridge.py kkm_client.py kkm_evidence.py LfoBuild.ps1 LfoCesWitness.ps1
LfoConfiguration.ps1 LfoConfigurationTui.ps1 LfoContextBudget.ps1 LfoDeepSeekProvider.ps1
LfoEpistemicAnnotationWorkflow.ps1 LfoEpistemicController.ps1 LfoEpistemicInteractionAnalytics.ps1
LfoEpistemicIntervention.ps1 LfoEpistemicObservatory.ps1 LfoEpistemicPolicyCapsule.ps1
LfoEpistemicStore.ps1 LfoEvidenceProvenance.ps1 LfoG12Arbitration.ps1 LfoG2Applicability.ps1
LfoG2CesPlan.ps1 LfoG2ClaimOutput.ps1 LfoG2CompactD3Handoff.ps1 LfoG2ComputePolicy.ps1
LfoG2ConditionalProposal.ps1 LfoG2ConstructOutput.ps1 LfoG2CoverageProposal.ps1 LfoG2D3Handoff.ps1
LfoG2Dcv.ps1 LfoG2DeferredOutput.ps1 LfoG2DeferredReview.ps1 LfoG2DeltaProposal.ps1
LfoG2DeterministicWitness.ps1 LfoG2EvidenceFirstProposal.ps1 LfoG2FieldDcv.ps1
LfoG2FindingAggregation.ps1 LfoG2FormalOutput.ps1 LfoG2InstalledRuntime.ps1
LfoG2IntegratedOrchestrator.ps1 LfoG2Intervention.ps1 LfoG2ModelConfig.ps1
LfoG2ObserveOrchestration.ps1 LfoG2P115Explore.ps1 LfoG2P117Selective.ps1
LfoG2P118Consolidated.ps1 LfoG2P120Runtime.ps1 LfoG2P121Runtime.ps1 LfoG2P122BRuntime.ps1
LfoG2P122Runtime.ps1 LfoG2P123Runtime.ps1 LfoG2P128Runtime.ps1 LfoG2PostArithmetic.ps1
LfoG2PostReview.ps1 LfoG2ProcessingStore.ps1 LfoG2RecordEvidence.ps1 LfoG2RoleSignature.ps1
LfoG2RuntimeProvenance.ps1 LfoG2Slots.ps1 LfoG2Stability.ps1 LfoG2TurnReview.ps1
LfoG2UnitEvidence.ps1 LfoIkhwanProvider.ps1 LfoKkmProvider.ps1 LfoKnowledgeHost.ps1
LfoKnowledgeProvider.ps1 LfoL3Indexer.ps1 LfoL3Planner.ps1 LfoL3Runtime.ps1 LfoL3Store.ps1
LfoL4Runtime.ps1 LfoMemoryStore.ps1 LfoMetacognitiveRouting.ps1 LfoMixedTurnEvidence.ps1
LfoModelControl.ps1 LfoP143BRouting.ps1 LfoP143CRouting.ps1 LfoP143Routing.ps1 LfoPrivacy.ps1
LfoProjectContext.ps1 LfoRecovery.ps1 LfoShishuoProvider.ps1 LfoStructuredMemory.ps1
LfoStructuredRetrieval.ps1 LfoTransfer.ps1 LfoTurnTelemetry.ps1 privacy-model.json
privacy_worker.py QwenChat.ps1 QwenMemory.ps1 shishuo/evidence.py shishuo/provider_bridge.py
shishuo/read_only.py shishuo/relations.py
""".split()]
paths += ["launch/" + name for name in """
Limit-OllamaLogs.ps1 Start-LFO-CPU.ps1 Start-LFO-GPU.ps1 Start-LFO-UMA.ps1 Start-LFO.ps1
Start-Ollama.ps1 Start-SurrealDB.ps1 View-LFOConversationLog.ps1 Watch-LFOService.ps1
""".split()]
paths += ["config/" + name for name in """
ConfigurationHelp.json EpistemicProfile.json EpistemicRegistry.psd1 G2Hybrid.config.psd1
host.example.psd1 knowledge-providers.example.psd1 knowledge-workspace.psd1 l1m-calibration.json
L4P1Policy.lock.json L4P1Policy.rules.json L4P2Integrity.compatibility-v1.json
L4P2Intervention.lock.json L4P2Intervention.map.json L4Runtime.psd1 p128-policy.json
p143-routing-patterns.json p143b-routing-patterns.json p143c-routing-patterns.json
QwenChat-L2Frozen.config.psd1 QwenChat.config.psd1
""".split()]
paths += ["policy/" + name for name in """
frontier-subagent.txt l2-structured-memory.txt memory-compaction-system.txt memory-note-system.txt
orchestrator-local-system.txt orchestrator-system.txt synthesis-system.txt
""".split()]

def git(*args):
    return subprocess.check_output(['git', *args])

tree = git('ls-tree', '-r', '-z', source, '--', *paths)
files = {}
with subprocess.Popen(['git', 'cat-file', '--batch'], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as cat:
    for row in tree.rstrip(b'\0').split(b'\0'):
        head, name = row.decode().split('\t')
        mode, kind, oid = head.split()
        if kind != 'blob' or mode not in ('100644', '100755'):
            raise ValueError(name)
        cat.stdin.write(oid.encode()+b'\n')
        cat.stdin.flush()
        length = int(cat.stdout.readline().split()[2])
        files[name] = cat.stdout.read(length)
        if cat.stdout.read(1) != b'\n':
            raise ValueError(name)
    cat.stdin.close()
if cat.returncode or set(files) != set(paths):
    raise SystemExit(f'Runtime input mismatch: {sorted(set(files) ^ set(paths))}')
with ZipFile(dest, 'x') as out:
    for name in sorted(files):
        entry = ZipInfo(name)
        entry.create_system = 0  # stable Windows metadata on every build host
        out.writestr(entry, files[name])
print(sha256(Path(dest).read_bytes()).hexdigest())
