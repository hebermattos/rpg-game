# ADR 0009: Persistent Android debug signing

## Status

Accepted.

## Context

The manual APK workflow previously generated a debug keystore on ephemeral
runners. Different certificates cannot update an existing Android installation
with the same application ID. A constant version code also prevented a clear
ordering of builds.

## Decision

- Require the repository secret `ANDROID_DEBUG_KEYSTORE_BASE64`, containing
  the testing-only keystore with the standard debug alias and password.
  Never silently generate a replacement in CI. Restore it with restricted
  permissions, verify the key is readable, verify the exported APK's single
  signer matches its certificate, and remove the temporary file after export.
- Provide a developer-side provisioning script that retains a private local
  backup and refuses to overwrite an existing repository secret. Administrators
  must coordinate initial provisioning and any deliberate rotation.
- Preserve the application ID and human-readable project version. Derive the
  Android version code from its checked-in base plus the manual workflow run
  number. Reruns of the same workflow run keep the same version code.
- Keep automatic CI test-only and APK generation manual.

## Consequences

The signing secret must be provisioned once before manual APK builds succeed.
If a previous signing key was discarded, installing the first persistently
signed APK may require uninstalling the previous one, which deletes local
application data. There is no method to recover the old private key from an
APK. The preserved debug key is not appropriate for production distribution.
Do not reduce the configured base or reset workflow numbering.

## Validation

Local tests exercised version-code validation, missing and malformed secrets,
restricted key permissions, provisioning without overwriting an existing
secret, and restoration of the same certificate using a temporary key and a
mocked GitHub CLI. No actual repository secret, APK or Android device was
used during these tests.
