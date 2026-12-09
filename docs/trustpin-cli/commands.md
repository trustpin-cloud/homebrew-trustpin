---
layout: default
title: Command Reference
---

# Command Reference

[Home](index.md) · **Commands** · [Automation & CI/CD](automation.md) · [Troubleshooting](troubleshooting.md)

```
trustpin-cli
├── configure                  Configure API credentials
├── user
│   └── info                   Show current user and organizations
├── projects
│   ├── list                   List projects
│   ├── get                    Show project details
│   ├── config                 Get configuration as JWS payload (JSON)
│   ├── upsert                 Add or update a certificate pin
│   ├── cleanup                Remove expired certificate pins
│   ├── sign                   Sign and publish configuration as JWS
│   ├── refresh-certs          Fetches updated certificate pins for a domain
│   ├── jws                    Fetch the published JWS from the CDN
│   └── attestation
│       ├── get                Show attestation status, policy and deployment
│       ├── update             Change the policy or deployment identifiers
│       ├── config             Get the policy payload to sign (JSON)
│       ├── sign               Sign the current policy version and publish it
│       ├── publish            Publish a policy signed elsewhere
│       └── bundle             Download the verifier deployment bundle
└── domains
    └── certificates           Look up certificates and pins for a domain
```

### Global flags

Available on every command:

| Flag | Description |
|---|---|
| `--verbose` | Verbose output: config file location, API URLs, HTTP status codes |
| `--debug` | Debug output |
| `--log-http` | Log HTTP requests and responses |
| `--version` | Print the CLI version |

Most commands also accept `--output json` for machine-readable output (see [Automation & CI/CD](automation.md)).

---

## configure

Configure the CLI with your TrustPin API credentials. Runs interactively when flags are omitted.

```bash
trustpin-cli configure [--api-base-url <url>] [--api-token <token>]
```

```text
$ trustpin-cli configure
API Base URL (https://api.trustpin.cloud): https://api.trustpin.cloud
API Token: tp_your_token_here
Configuration saved successfully!
```

Credentials are stored in `~/.trustpin/cli/config.properties`. You can also configure the CLI entirely through environment variables — see [Automation & CI/CD](automation.md#environment-variables).

---

## user info

Show the authenticated user and their organizations. Useful as a quick credentials check, and for finding your organization ID.

```bash
trustpin-cli user info [--output json]
```

```text
$ trustpin-cli user info
═══ User Information ═══
ID: 6f0c1a2b-3d4e-5f60-7182-93a4b5c6d7e8
Name: Jane Developer
Email: jane@example.com

── Organizations ──
• Example Org (0a1b2c3d-4e5f-6071-8293-a4b5c6d7e8f9)
```

---

## projects list

List all projects you have access to, with their IDs, type, domain count, and publish status.

```bash
trustpin-cli projects list [--output json]
```

```bash
# Extract project names for scripting
trustpin-cli projects list --output json | jq -r '.data.projects[].name'
```

---

## projects get

Show detailed information about one project: configuration and published versions, public key, and per-domain pin counts. Warns when the latest configuration version has not been published yet.

```bash
trustpin-cli projects get <organization-id> <project-id> [--output json]
```

```text
$ trustpin-cli projects get 0a1b2c3d-4e5f-6071-8293-a4b5c6d7e8f9 9f8e7d6c-5b4a-3928-1706-f5e4d3c2b1a0
═══ Project Details ═══
Name: Example Mobile App
Type: Managed CDN with Cloud Keys
Configuration Version: 3
Published Version: 2
⚠️  Warning: Latest configuration (v3) is not yet published (v2)
Domains: 2
    • Domain: example.com        (1 pin)
    • Domain: api.example.com    (1 pin)
```

Right after a project is created, the API looks up each domain's certificates to fill in its first pins. While that lookup is running, or after it has failed, the domain shows a `Pin lookup:` line, and in JSON a `pin_discovery` field set to `pending` or `failed`. When there is nothing to report, the line and the field are left out. A domain whose lookup failed stays without pins until you add them with `projects upsert` or `projects refresh-certs`.

---

## projects config

Print the project's current (stored, not necessarily published) configuration in JWS payload format. Output is always JSON.

```bash
trustpin-cli projects config <organization-id> <project-id>
```

---

## projects upsert

Add a certificate pin to a domain in a project, or update an existing pin's expiration. If the domain does not exist in the project yet, it is added.

```bash
trustpin-cli projects upsert <organization-id> <project-id> \
  --domain <fqdn> \
  --pin <type>:<value> \
  [--expires <ISO8601-datetime>] \
  [--dry-run] \
  [--output json]
```

| Flag | Description |
|---|---|
| `--domain` | Domain name (FQDN) — required |
| `--pin` | Pin as `<type>:<value>` — required |
| `--expires` | Pin expiration (ISO 8601, e.g. `2026-04-13T08:37:02Z`) |
| `--dry-run` | Show the request that would be sent without submitting it |

**Pin types**

| Type | Meaning |
|---|---|
| `spki-sha256` | SPKI SHA-256 fingerprint (recommended) |
| `spki-sha512` | SPKI SHA-512 fingerprint |
| `sha256` | Certificate SHA-256 fingerprint |
| `sha512` | Certificate SHA-512 fingerprint |

SPKI pins are recommended because they pin the public key rather than a specific certificate, so they survive certificate renewals that reuse the same key pair.

```bash
$ trustpin-cli projects upsert $ORG_ID $PROJECT_ID \
    --domain api.example.com \
    --pin spki-sha256:oxVSdCLgthL3M5Vnnzepq8WWlkUfRPYkpjLpm+wn+1o= \
    --expires 2026-04-13T08:37:02Z
✓ Domain: api.example.com
  • Added pin: spki-sha256:oxVSdCLgth... (expires 2026-04-13T08:37:02Z)

✓ Project updated successfully
  Configuration version: 5 → 6
  ⚠️  Remember to sign and publish: trustpin-cli projects sign ...
```

> **Note:** `upsert` updates the stored configuration only. Changes are not live until you run [`projects sign`](#projects-sign).

Combine with `domains certificates` to pin a discovered certificate in one step:

```bash
SPKI=$(trustpin-cli domains certificates api.example.com --output json | \
  jq -r '.data.certificates[0].spkiSha256')

trustpin-cli projects upsert $ORG_ID $PROJECT_ID \
  --domain api.example.com \
  --pin spki-sha256:$SPKI \
  --expires 2026-04-13T08:37:02Z
```

---

## projects cleanup

Remove already-expired certificate pins from every domain in a project.

```bash
trustpin-cli projects cleanup <organization-id> <project-id> [--dry-run] [--output json]
```

- Only pins whose expiration is set **and in the past** are removed; pins without an expiry are kept.
- Domains are never removed — a domain left with zero pins remains in the project.
- Expired CA authorizations are removed too. A domain on an issuer or root policy left without any CA key is set to strict leaf in the same cleanup (`switched_to_strict_leaf` in JSON); which is how devices already treat an issuer or root policy without a valid key.
- The configuration version is incremented only when something is removed or a domain is set to strict leaf, and the operation is idempotent.
- Use `--dry-run` to see how many pins would be removed without changing anything, and add `--verbose` for a per-domain breakdown.

```text
$ trustpin-cli projects cleanup $ORG_ID $PROJECT_ID --dry-run
Dry run: 2 expired pin(s) would be removed (no changes made)

  Run without --dry-run to remove them: trustpin-cli projects cleanup ...

$ trustpin-cli projects cleanup $ORG_ID $PROJECT_ID
Removed 2 expired pin(s)

  ⚠️  Remember to sign and publish: trustpin-cli projects sign ...
```

> **Note:** like `upsert`, `cleanup` updates the stored configuration only — run [`projects sign`](#projects-sign) afterwards to publish.

---

## projects refresh-certs

Refresh the certificate pins for **one domain** from the certificates TrustPin can currently see.

```bash
trustpin-cli projects refresh-certs <organization-id> <project-id> \
  --domain <fqdn> [--remove-expired] [--dry-run] [--output json]
```

| Flag | Description |
|---|---|
| `--domain` | Domain name (FQDN) to refresh — **required** |
| `--remove-expired` | Also drop pins **for this domain** whose expiry is in the past |
| `--dry-run` | Show the PATCH request without submitting it |

Where `upsert` requires you to supply a pin by hand, `refresh-certs` looks the certificates up for you: the **live** certificate presented in a TLS handshake, plus every unexpired issuance found in the public **Certificate Transparency** logs. If the domain is not yet in the project, it is added.

- Pins are written as **SPKI SHA-256** — the digest that survives a renewal reusing the same key, and the only one available for CT entries recorded as precertificates.
- **Existing pins are never discarded.** A certificate that is already pinned has its expiry refreshed rather than being pinned twice, including when the existing pin was added by `upsert` using a different digest type. A pin the lookup did not return is left alone.
- **If the lookup fails or returns no certificates, nothing changes at all** — including expired-pin removal — so a transient DNS or TLS failure can never strip a domain's pins.
- Re-running the command when nothing has changed sends no request, so the configuration version is not bumped for no reason.

```text
$ trustpin-cli projects refresh-certs $ORG_ID $PROJECT_ID --domain api.example.com
Domain: api.example.com
  7 certificate(s) returned by TrustPin

  + Added   spki-sha256:heXXXV6YUWtMPE... (expires 2027-01-14T00:00:00Z)
  ~ Updated spki-sha256:Ab12Cd34Ef56Gh... (expiry 2026-07-01T00:00:00Z -> 2027-03-02T00:00:00Z)
  = 4 pin(s) already up to date

Project updated successfully
  Configuration version: 12 -> 13
  Remember to sign and publish: trustpin-cli projects sign ...
```

> **Note:** `--remove-expired` is scoped to the domain you name. To sweep expired pins across **every** domain in the project, use [`projects cleanup`](#projects-cleanup) instead.

> **Note:** like `upsert` and `cleanup`, `refresh-certs` updates the stored configuration only — run [`projects sign`](#projects-sign) afterwards to publish.

---

## projects sign

Sign the project's current configuration as a JWS and publish it to the TrustPin CDN. This is what makes staged changes live for your apps.

```bash
trustpin-cli projects sign <organization-id> <project-id> \
  [--private-key <path>] [--password-stdin] [--dry-run] [--output json] \
  [--ca-policy-digest <digest>]
```

| Flag | Description |
|---|---|
| `-k, --private-key` | Path to a PEM private key file — required for BYOK projects |
| `--password-stdin` | Read the master password from the first line of standard input |
| `-p, --password` | **Deprecated.** Master password as an argument — visible in the process list and shell history. Use `TRUSTPIN_MASTER_PASSWORD` or `--password-stdin` |
| `--dry-run` | Sign and verify locally without publishing — nothing is uploaded |
| `--ca-policy-digest <digest>` | The pinning policy digest you approved after reviewing it. Required whenever an issuer or root policy is involved (see below) |
| `--allow-no-valid-leaf-pin`, `--allow-domain-without-valid-pins`, `--allow-oversize` | **Deprecated.** Accepted so that existing scripts keep running; they have no effect (see below) |

The project must be a cloud-key or BYOK project. For any other project type the command stops as soon as it has read the project, with `UNSUPPORTED_PROJECT_TYPE` (exit code 4): nothing else is read, no password is asked for, and nothing is signed or uploaded.

A domain with no pins is signed and published without pins. Depending on how the app is configured, that domain is then either not pinned or not reachable. If the project's pin lookup for such a domain is still running or has failed (see [projects get](#projects-get)), `sign` prints a warning naming the domain and still publishes. With `--output json` the warnings are in a `warnings` list. A dry run reports the same warnings, so a pipeline that must not publish a pinless domain can check first:

```bash
trustpin-cli projects sign $ORG_ID $PROJECT_ID --dry-run --output json | jq -e '(.data.warnings // []) | length == 0' \
  && trustpin-cli projects sign $ORG_ID $PROJECT_ID
```

### The review

Before signing, the command builds the exact payload it will sign and shows a review computed from those bytes (`data.review` with `--output json`): per domain the policy, every leaf pin and CA authorization with its expiry, the certificate of each CA authorization, the changes against the published configuration, warnings, the size of the signed file and the **pinning policy digest**.

The published configuration is fetched and verified with the public half of your signing key, never with a key from the CDN. If a file is obtained and does not verify with that key, nothing is signed, with or without a digest (`PUBLISHED_CONFIGURATION_UNVERIFIED`). The changes are computed against what an SDK 8.0.0 enforces from that file: a domain listed twice in it counts as not published (devices fail every connection to it), CA authorizations in a file without `project_id` count as granting nothing, and a file that an SDK 8.0.0 rejects as a whole counts as not available. The review lists these cases under "as published".

### Pinning policies and the digest

The run needs `--ca-policy-digest` with the digest of the policy being signed when:

- the configuration being signed carries a CA authorization, or
- the published configuration carries one, or
- the published configuration is not available (it cannot be fetched, or an SDK 8.0.0 would reject it).

A digest is never taken from the API. Obtain it with a dry run, review it, then publish exactly that policy:

```bash
# 1. Review and obtain the digest; nothing is published
trustpin-cli projects sign $ORG_ID $PROJECT_ID --private-key key.pem --dry-run
# 2. Publish exactly the policy you reviewed
trustpin-cli projects sign $ORG_ID $PROJECT_ID --private-key key.pem --ca-policy-digest <digest from step 1>
```

Without the digest, or with another one, nothing is signed: the command prints the review and the digest it computed and fails with `CA_POLICY_DIGEST_REQUIRED` or `CA_POLICY_DIGEST_MISMATCH`. The digest covers the project, the domains with an issuer or root policy, their role, keys and expiry. It does not cover leaf pins, so a routine leaf refresh keeps it. Removing the last CA authorization needs the digest of "no issuer or root policy", which a dry run prints too. The CLI never changes a pinning policy: policies are selected and CAs approved in the console.

When CA pinning is not enabled for the organization, a configuration that widens the pinning policy of the published one is refused before signing (`CA_PINNING_NOT_ENABLED`). When the published configuration is not available, any issuer or root policy in the configuration counts as widening. Narrowed or unchanged policies publish.

Two configurations are never signed, and no flag overrides it, because apps on SDKs before 8.0.0 would break:

- A domain with an issuer or root policy and no unexpired leaf pin (`CA_LEAF_PIN_REQUIRED`): those apps check leaf pins only and would refuse the server. Add its leaf pin, or set the domain to strict leaf, in the console.
- A signed file larger than SDKs before 8.0.0 load (`CONFIGURATION_TOO_LARGE_FOR_OLDER_SDKS`): those apps would stop updating. Remove pins or domains.

A configuration too large even for SDK 8.0.0 and later is not signed (`CONFIGURATION_TOO_LARGE`). Remove pins or domains.

### Publication

The publish request names the version the CLI saw published. If another version was published in between, the API refuses it (`PUBLISHED_VERSION_CHANGED`) and the command can be run again to review the new publication.

A run reports the configuration as published only when the API's answer carries the publication record and its content digest and pinning policy digest match what the CLI signed. An answer without the record fails with `PUBLICATION_UNCONFIRMED`: the publication is unconfirmed, and `projects get` shows what is published. A digest that disagrees fails with `CONTENT_DIGEST_DISAGREES` or `POLICY_DIGEST_DISAGREES`. When the API stores the version but distribution is still pending, the command exits 0 and says "stored; distribution pending; no new signature needed".

### Exit codes of `sign`

| Exit code | Error codes |
|---|---|
| `0` | Published, or distribution pending; a dry run that completed |
| `2` | `PUBLICATION_UNCONFIRMED`, `CONTENT_DIGEST_DISAGREES`, `POLICY_DIGEST_DISAGREES`, `PUBLISHED_VERSION_CHANGED`, `VERSION_ALREADY_PUBLISHED`, `PUBLISHED_CONFIGURATION_UNREADABLE`, `CA_STATE_UNAVAILABLE`, `PUBLISH_IN_PROGRESS`, `PUBLISH_CONFLICT` |
| `4` | `CA_POLICY_DIGEST_REQUIRED`, `CA_POLICY_DIGEST_MISMATCH`, `INVALID_CA_POLICY_DIGEST`, `CA_POLICY_DIGEST_UNDEFINED`, `PROJECT_BINDING_MISMATCH`, `CA_LEAF_PIN_REQUIRED`, `CONFIGURATION_TOO_LARGE_FOR_OLDER_SDKS`, `CONFIGURATION_TOO_LARGE`, `UNSUPPORTED_PROJECT_TYPE` |
| `6` | `INVALID_KEY_PAIR` |
| `8` | `PUBLISHED_CONFIGURATION_UNVERIFIED`, `CA_CERTIFICATE_MISMATCH`, `CA_EXPIRY_AFTER_CERTIFICATE`, `INCORRECT_PASSWORD`, signature failures |
| `10` | `CA_PINNING_NOT_ENABLED` |

The other codes are listed in [Automation](automation.md#exit-codes).

### Providing the master password

Cloud-key projects, and BYOK keys stored encrypted, need the master password. It is taken from the first of these that is present:

1. `--password-stdin` — the first line of standard input:
   ```bash
   vault kv get -field=password secret/trustpin | \
     trustpin-cli projects sign <organization-id> <project-id> --password-stdin
   ```
2. The `TRUSTPIN_MASTER_PASSWORD` environment variable — the usual choice in CI.
3. An interactive prompt, when the command runs in a terminal.

With no terminal and neither of the first two, the command fails with `PASSWORD_REQUIRED` instead of waiting for input. `projects attestation sign` takes the password the same way.

`--password <value>` is still accepted, with a warning on stderr. Avoid it: arguments are visible to other users of the machine in the process list and are saved in the shell history.

### Rehearsing with `--dry-run`

`--dry-run` performs every step of a real run up to the upload — loads the configuration, checks the CA certificates, reads and decrypts the private key, checks it against the project's public key, verifies the published configuration, builds the review, signs the payload and verifies the resulting signature — and then stops. Nothing is uploaded and nothing about the project changes. It prints the pinning policy digest; a dry run is how a reviewer obtains the digest to approve.

That makes it the way to confirm a key file and master password are correct, **and that they belong to this project**, before committing to a publish. A mismatched key still fails with `INVALID_KEY_PAIR`; a wrong password still fails with `INCORRECT_PASSWORD`.

A dry run does not stop for a missing digest or a refusal. It shows the signed JWS only when a real run with the same flags would publish it. Otherwise it withholds the JWS and lists what that run would still need (the digest, or CA pinning enabled for the organization) or why it would be refused, in `data.would_need` with `--output json`, so a dry-run signature never stands in for an approval nobody gave.

### Seeing the signed JWS

Both `--dry-run` and `--verbose` print the signed token, so you can inspect or verify it yourself. A dry run prints it only when a real run with the same flags would publish it (see above):

```text
═══ Signed JWS ═══
  Header: eyJhbGciOiJFUzI1NiIsImtpZCI6...
  Payload: eyJkb21haW5zIjpbeyJkb21haW4i (354 chars)
  Signature: uwgnUpsq42OXoTnS2ZfY9fmeDI0y...
  Length: 533 chars

eyJhbGciOiJFUzI1NiIs....eyJkb21haW5zIjpb....uwgnUpsq42OXoTnS2Zf
```

The full compact serialization is printed on its own line so it can be copied or piped into a verifier. In `--output json` the same value appears as `data.jws`. It is only included when asked for, because it is long — it is not a secret, since the identical token is served from the public CDN once published.


**Cloud-managed keys** — for projects of type *Managed CDN with Cloud Keys*, no key file is needed; you'll be prompted for your master password:

```text
$ trustpin-cli projects sign $ORG_ID $PROJECT_ID
Master password: ****
...
Configuration published successfully!
```

**Bring Your Own Key (BYOK)** — for BYOK projects, supply your private key:

```bash
trustpin-cli projects sign $ORG_ID $PROJECT_ID --private-key ./my-private-key.pem
```

---

## projects jws

Fetch the currently **published** JWS configuration from the CDN — the exact payload your mobile apps are fetching.

```bash
trustpin-cli projects jws <organization-id> <project-id> \
  [--verify] [--decode] [--output-file <path>]
```

| Flag | Description |
|---|---|
| `--verify` | Verify the JWS signature using the public key from the CDN |
| `--decode` | Decode and display the JWS header and payload |
| `--output-file` | Save the raw JWS to a file |

`--verify` and `--decode` refuse a configuration whose header carries a `fido` member, whatever its value: WebAuthn signing is no longer supported, and a pin configuration is signed in one form only, ES256 with a raw 64-byte signature.

```text
$ trustpin-cli projects jws $ORG_ID $PROJECT_ID --decode
JWS Header:
  Algorithm: ES256
  Type: JWT

Payload:
  Spec: v1.0.0
  Version: 3
  Issued At: 2026-06-11T13:24:44Z
  Domains: 1
    - api.example.com (2 pins)

Current DB Version: 3
Published Version: 3

Published version is up to date
```

Use cases:

- **Verify what's live** — check the configuration currently served to production apps
- **Validate signing** — confirm that `projects sign` actually published
- **Debug pinning issues** — compare what the app fetches with what you expect
- **Testing & auditing** — save the JWS for local testing (`--output-file`) or compliance archives

---

## projects attestation

Manage a project's app attestation policy: the file your self-hosted attestation verifiers load from the TrustPin CDN (`attest.jws.b64`). Attestation is set up, and published for the first time, in the TrustPin console; disabling, re-enabling and the go-live checklist stay there too. It is available for cloud-key and BYOK projects.

Like pin configurations, a change takes two steps: `update` stores it as a new policy version, and `sign` signs that version with the project key and publishes it. Running verifiers pick it up at their next policy refresh (every 5 minutes by default), with no redeploy.

The [DevOps guide](https://github.com/trustpin-cloud/cloud-console-cli/blob/main/DEVOPS_ATTESTATION.md) covers CI publishing, signing outside the CLI, and every error code.

### projects attestation get

```bash
trustpin-cli projects attestation get <organization-id> <project-id> [--output json]
```

Shows the status (`pending`, `active` or `disabled`), the policy version and the published one, the policy URL, the apps per platform, and the verifier URL of each environment.

```text
═══ App Attestation ═══
  Status: active
  Policy version: 4
  Published version: 3
  Policy URL: https://cdn.trustpin.cloud/<org-id>/<project-id>/attest.jws.b64

── Policy ──
  Mode: enforce
  Tokens: access tokens 3600s, binding required
  Apple: 1 app(s), development builds refused
  • ABCDE12345.com.example.app
  Android: 1 app(s), evidence either
  • com.example.app (2 signing digest(s))
  Debug tokens: off

── Deployment ──
  Environments: 1
  • production: https://attest.example.com

Version 4 is not published yet: run 'trustpin-cli projects attestation sign <org-id> <project-id>'.
```

`--output json` returns the full settings, with `data.policy` and `data.deployment` in the shape `update` takes back.

### projects attestation update

```bash
trustpin-cli projects attestation update <organization-id> <project-id> --file <settings.json | ->
```

Stores a JSON file holding `{"policy": …, "deployment": …}`, either or both and nothing else. A policy that differs from the stored one becomes a new version; an identical one keeps its version; deployment identifiers never change it. The API rejects the first invalid field and names it (`policy.android.apps[0].signingCertSha256[1]: …`), including misspelt field names.

```bash
trustpin-cli projects attestation get $ORG_ID $PROJECT_ID --output json \
  | jq '.data | {policy, deployment}' > attestation.json
trustpin-cli projects attestation update $ORG_ID $PROJECT_ID --file attestation.json
```

### projects attestation sign

```bash
trustpin-cli projects attestation sign <organization-id> <project-id> \
  [--private-key <path>] [--password-stdin] [--dry-run] [--jws-out <file>] [--output json]
```

| Flag | Description |
|---|---|
| `-k, --private-key` | Path to a PEM private key file — required for BYOK projects |
| `--password-stdin` | Read the master password from the first line of standard input |
| `-p, --password` | **Deprecated.** Master password as an argument — visible in the process list and shell history. Use `TRUSTPIN_MASTER_PASSWORD` or `--password-stdin` |
| `--dry-run` | Sign and verify locally without publishing — nothing is uploaded |
| `--jws-out` | Also write the signed policy to a file, for `attestation publish` |

Signs the current policy version with the project key, checked against the project's public key first, and publishes it. The status is checked before the key is loaded: a disabled project, or one still waiting for its first publish in the console, fails without asking for a password. When the current version is already published, the command succeeds with `Version N is already published - nothing to sign`.

### projects attestation config

```bash
trustpin-cli projects attestation config <organization-id> <project-id> [--raw]
```

Prints the payload of the current version exactly as it is to be signed, in the response envelope (`data.payload`), or alone with `--raw`. To sign it with your own tooling, sign it unchanged as a compact JWS with the header `{"alg": "ES256", "typ": "trustpin-attest-policy+jwt", "kid": "tprn::project::<org-id>::<project-id>-key"}`.

### projects attestation publish

```bash
trustpin-cli projects attestation publish <organization-id> <project-id> --jws <file | -> [--output json]
```

Publishes a policy signed by `attestation sign --jws-out` or by your own signer. The signature is checked against the project's public key before the upload; the API also requires the signed version to be the current one and newer than the published one. A policy signed by your own signer must contain every field of the payload `attestation config --raw` returned, including `false` values and empty lists; the API refuses one with a field missing. A policy whose header carries a `fido` member, whatever its value, is refused before the upload (`INVALID_JWS`, exit code 4): WebAuthn signing is no longer supported.

### projects attestation bundle

```bash
trustpin-cli projects attestation bundle <organization-id> <project-id> \
  --format compose|kubernetes|env [--environment <name>] [--out <dir>] [--force]
```

Downloads the files that deploy the verifier for this project, with its identifiers filled in, the verifier image pinned, and every secret left as a placeholder. Without `--out` the files are printed; with it they are written there, keeping existing files unless `--force` is given. `--environment` picks an environment of the deployment identifiers (default: the only one, else `production`).

### Errors

| Message | Cause |
|---|---|
| *App attestation is not set up for this project. Set it up in the TrustPin console.* | No attestation for this project (exit code 5) |
| *App attestation is disabled for this project. Re-enable it in the TrustPin console.* | Attestation is disabled (exit code 4) |
| *The first publish must be done in the TrustPin console.* | The project has never been published (exit code 4) |
| *Unsupported project type: …* | `sign` or `publish` for a project that is neither a cloud-key nor a BYOK project; nothing is read further, signed or uploaded (exit code 4) |

---

## domains certificates

Look up all known SSL/TLS certificates for a domain: the live certificate plus any discovered via Certificate Transparency logs. Every certificate is reported with all four pin formats, its validity window, subject alternative names, key and signature details, CAA issuer, and CT log information — ready to use with `projects upsert`, or applied automatically by [`projects refresh-certs`](#projects-refresh-certs).

```bash
trustpin-cli domains certificates <domain-name> [--output json]
```

Each entry is labelled with where it was observed — `(live)` for the certificate the server actually presents in a TLS handshake, `(Certificate Transparency)` for one found in the public logs — and a summary line counts each.

```text
$ trustpin-cli domains certificates api.example.com

═══ Certificates for api.example.com ═══
  Total certificates: 2
  Sources: 1 live, 1 from Certificate Transparency

── Certificate 1 (live) ──
  Common Name: api.example.com
  Issuer: CN=R11,O=Let's Encrypt,C=US
  Subject Alt Names: api.example.com, www.example.com
  Valid From: 2026-03-01T00:00:00Z
  Expires At: 2026-12-31T23:59:59Z
  Public Key: EC 256 bits
  Signature Algorithm: SHA256-RSA
  SHA-256: heXXXV6YUWtMPE/dUyZ6ESBpkOibPSeHseRAnp4dQJg=
  SPKI SHA-256: oxVSdCLgthL3M5Vnnzepq8WWlkUfRPYkpjLpm+wn+1o=
  CAA Issuer: letsencrypt.org
  CT SCT Logs: 2

── Certificate 2 (Certificate Transparency) ──
  Common Name: api.example.com
  Issuer: CN=R10,O=Let's Encrypt,C=US
  Expires At: 2027-01-31T23:59:59Z
  SHA-256: (not available for this record)
  SHA-512: (not available for this record)
  SPKI SHA-256: fFq2hLnpGYtMuP8wR3vKdN7xZaQcEj5TbVm1oXsY9Uk=
```

Two things worth knowing when reading the output:

- **`(not available for this record)` is expected, not an error.** A CT log entry that holds only the *precertificate* has no usable certificate digest — a precertificate's hash never matches what a server sends, so the API withholds it rather than offering an unpinnable value. The **SPKI** digest is shared between a certificate and its precertificate, which is why it is always present and why it is the pin TrustPin recommends.
- **`Valid From` may be flagged `(not yet valid)`.** A certificate issued ahead of its deployment can be pinned before the server starts serving it, so it is shown rather than hidden.

`--output json` returns every field of the API response verbatim, including `source`, `subjectAlternativeNames`, `notBefore`, `keyAlgorithm`, `keySize` and `signatureAlgorithm`.
