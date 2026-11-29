@{
    SchemaVersion = 1
    DefaultProfile = 'COMPACT_CPU'
    # Scheduling is independent of semantic profile and device placement.
    # Portable conservative default; MS1 experiments can explicitly enable parallelism.
    Execution = @{
        Parallelism = $false
        Topology = 'AUTO'
        EdgeDeviceId = ''
        MainDeviceId = ''
    }
    # Model roles are independent of placement, scheduling and semantic profile.
    # Empty frontier binding means no frontier dispatch by this experimental policy.
    Models = @{
        Main = @{ Adapter = 'OLLAMA_CHAT'; ModelId = 'lfo-qwen3.5-35b-uma16k:latest' }
        Edge = @{ Adapter = 'FLM_SYSTEMONE'; ModelId = 'd3:nano' }
        Frontier = @{ Adapter = ''; ModelId = ''; Enabled = $false }
    }
    # Integrated P129 model roles. No pulls or service starts from the catalog.
    # AUTO = host profile/explicit -Model; MAIN = reuse selected generator.
    RuntimeModels = @{
        Main = 'AUTO'
        Reviewer = 'MAIN'
        Primary = @{ ModelId='d3:nano'; Adapter='FLM_SYSTEMONE'; Endpoint='http://127.0.0.1:52625'; Aliases=@('d3:nano','d3-nano'); TimeoutSec=12 }
        Secondaries = @(
            @{ ModelId='nemotron3.5-bolt-dflash:e4b'; Adapter='FLM_CHAT'; Endpoint='http://127.0.0.1:52625'; Aliases=@('nemotron3.5-bolt-dflash:e4b'); TimeoutSec=40 }
        )
    }
    Catalog = @(
        @{ ModelId='lfo-qwen3.5-35b-uma16k:latest'; Adapter='OLLAMA_CHAT'; Note='Accepted MS1 reference' }
        @{ ModelId='qwen3.5:35b-a3b-q8_0'; Adapter='OLLAMA_CHAT'; Note='Existing Qwen family candidate' }
        @{ ModelId='qwen3.5:4b-q4_K_M'; Adapter='OLLAMA_CHAT'; Note='Small GPU or CPU helper; not a new family' }
        @{ ModelId='inkling-2-mini:26b-a5b-iq4_NL'; Adapter='OLLAMA_CHAT'; Note='Inkling-2-Mini; Wiki 2026-11-28; compatibility unverified' }
        @{ ModelId='gpt-oss:20b'; Adapter='OLLAMA_CHAT'; Note='Alternative family suggestion; local compatibility unverified' }
        @{ ModelId='gemma3:27b'; Adapter='OLLAMA_CHAT'; Note='Alternative family suggestion; local compatibility unverified' }
        @{ ModelId='d3:nano'; Adapter='FLM_SYSTEMONE'; Note='Accepted primary; readiness requires endpoint probe' }
        @{ ModelId='nemotron3.5-bolt-dflash:e4b'; Adapter='FLM_CHAT'; Note='Accepted secondary; readiness requires endpoint probe' }
    )
    Profiles = @{
        COMPACT_CPU = @{ PredicateContract = 'COMPACT'; CpuGate = $true }
        SCOPED_CPU  = @{ PredicateContract = 'SCOPED';  CpuGate = $true }
    }
}
