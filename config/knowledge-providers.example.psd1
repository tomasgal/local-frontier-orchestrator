# Copy to the local install config directory as knowledge-providers.psd1.
# Replace placeholders with local paths and the verified corpus fingerprint.
# No passwords, no private paths, no automatic provisioning or import.
@{
    SchemaVersion = 1
    Providers = @(
        @{
            Adapter = 'shishuo'
            Project = 'knowledge'
            Corpus = 'shishuo'
            Settings = @{
                Endpoint = 'http://127.0.0.1:18080'
                CredentialPath = 'REPLACE_WITH_LOCAL_DPAPI_CREDENTIAL_PATH'
                Fingerprint = 'REPLACE_WITH_VERIFIED_CORPUS_FINGERPRINT'
                Python = 'REPLACE_WITH_LOCAL_PYTHON_EXECUTABLE_PATH'
            }
        }
    )
}
