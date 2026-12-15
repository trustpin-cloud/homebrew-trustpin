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
│   ├── keys
│   │   ├── list               Show the signing keys and profiles of a project
│   │   └── register           Propose the ES512 key of a BYOK project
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
  [--private-key <path>] [--private-key-es512 <path>] [--password-stdin] [--dry-run] [--output json] \
  [--signer <program> [--signer-mode message|digest] [--signer-timeout <duration>]] \
  [--ca-policy-digest <digest>]
```

| Flag | Description |
|---|---|
| `-k, --private-key` | Path to a PEM private key file — required for BYOK projects |
| `--private-key-es512` | Path to the ES512 (P-521) private key, an unencrypted PEM file — required for BYOK projects whose `es512-v1` signing profile is active |
| `--password-stdin` | Read the master password from the first line of standard input |
| `-p, --password` | **Deprecated.** Master password as an argument — visible in the process list and shell history. Use `TRUSTPIN_MASTER_PASSWORD` or `--password-stdin` |
| `--dry-run` | Sign and verify locally without publishing — nothing is uploaded |
| `--signer <program>`, `--signer-mode`, `--signer-timeout` | Sign with a program, for keys that stay in a KMS or an HSM (BYOK projects). In place of the key files. See [Signing with a key in a KMS or an HSM](#signing-with-a-key-in-a-kms-or-an-hsm) |
| `--ca-policy-digest <digest>` | The pinning policy digest you approved after reviewing it. Required whenever an issuer or root policy is involved (see below) |
| `--allow-no-valid-leaf-pin`, `--allow-domain-without-valid-pins`, `--allow-oversize` | **Deprecated.** Accepted so that existing scripts keep running; they have no effect (see below) |

**Signing profiles.** A project can publish two files: `jws.b64` for apps built with SDK 8 and earlier, and `jws.es512.b64` for apps built with SDK 9. The command signs one file for each active signing profile, over the same payload, and publishes them together. For a cloud project the master password opens the two keys. For a BYOK project give the P-521 key with `--private-key-es512`.

**CLI 9.1 or later.** A project with two active signing profiles needs one file for each profile in every publication. Only CLI 9.1 and later sign the two files. The same applies to a project that publishes `jws.es512.b64` only. The API refuses an older CLI for such a project (`cli_upgrade_required`): the message says that the project can only be signed for with TrustPin CLI 9.1 or later, and nothing is signed. Everyone who signs for the project, people and pipelines, must use CLI 9.1 or later before an owner or an admin activates SDK 9 signing in the console. Check your version with `trustpin-cli --version`.

After a signing profile is activated, the published version has no file for it. When the project has no new configuration version, `projects sign` signs the published version for that profile and publishes that file only. The published configuration does not change. Before the ES512 key signs, the CLI verifies the stored file. For a BYOK project, give `--private-key` too: the CLI then verifies the stored file with the key in that file, which you hold, and not with the key in the answer of the API.

**A frozen profile.** An owner or an admin can stop the updates of `jws.b64` in the console (the signing profile `legacy-es256` is then frozen). The command then signs and publishes `jws.es512.b64` only. It does not use the ES256 key: a BYOK project gives `--private-key-es512` only, and `--private-key` is ignored. Apps built with SDK 8 and earlier keep their last configuration. When the updates are started again, the next run publishes the two files. In the JSON output, `signature.profiles` lists the profiles that the run signed for.

**A project with the ES512 key only.** A project that was created after TrustPin switched new projects to SDK 9 has one key, an ES512 key, and one file, `jws.es512.b64`. It has no `jws.b64`: an app built with SDK 8 or earlier cannot use it. The command signs and publishes that one file. A BYOK project gives `--private-key-es512` only. A BYOK project of this kind is created without a key: until its first key is registered ([projects keys register](#projects-keys-register)) and approved, the command stops with `NO_SIGNING_KEY` (exit code 4) and publishes nothing.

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

Each file is measured with its own signature against the limit of the SDKs that read it. The limit of SDKs before 8.0.0 applies to `jws.b64` only. `jws.es512.b64` is about 92 bytes larger than `jws.b64` and has the limit of SDK 8.0.0 and later only. The review shows the size of each file that the run signs.

### Publication

The publish request names the version the CLI saw published. If another version was published in between, the API refuses it (`PUBLISHED_VERSION_CHANGED`) and the command can be run again to review the new publication.

A run reports the configuration as published only when the API's answer carries the publication record and its content digest and pinning policy digest match what the CLI signed. An answer without the record fails with `PUBLICATION_UNCONFIRMED`: the publication is unconfirmed, and `projects get` shows what is published. A digest that disagrees fails with `CONTENT_DIGEST_DISAGREES` or `POLICY_DIGEST_DISAGREES`. When the API stores the version but distribution is still pending, the command exits 0 and says "stored; distribution pending; no new signature needed".

### Exit codes of `sign`

| Exit code | Error codes |
|---|---|
| `0` | Published, or distribution pending; a dry run that completed |
| `2` | `PUBLICATION_UNCONFIRMED`, `CONTENT_DIGEST_DISAGREES`, `POLICY_DIGEST_DISAGREES`, `PUBLISHED_VERSION_CHANGED`, `VERSION_ALREADY_PUBLISHED`, `PUBLISHED_CONFIGURATION_UNREADABLE`, `CA_STATE_UNAVAILABLE`, `PUBLISH_IN_PROGRESS`, `PUBLISH_CONFLICT`, `CLI_UPGRADE_REQUIRED`, `PUBLICATION_NOT_STORED` |
| `4` | `CA_POLICY_DIGEST_REQUIRED`, `CA_POLICY_DIGEST_MISMATCH`, `INVALID_CA_POLICY_DIGEST`, `CA_POLICY_DIGEST_UNDEFINED`, `PROJECT_BINDING_MISMATCH`, `CA_LEAF_PIN_REQUIRED`, `CONFIGURATION_TOO_LARGE_FOR_OLDER_SDKS`, `CONFIGURATION_TOO_LARGE`, `UNSUPPORTED_PROJECT_TYPE`, `MISSING_PRIVATE_KEY_ES512`, `NO_SIGNING_KEY`, `NO_ACTIVE_SIGNING_PROFILE`, `UNKNOWN_SIGNING_PROFILE` |
| `6` | `INVALID_KEY_PAIR` |
| `8` | `PUBLISHED_CONFIGURATION_UNVERIFIED`, `CA_CERTIFICATE_MISMATCH`, `CA_EXPIRY_AFTER_CERTIFICATE`, `INCORRECT_PASSWORD`, signature failures |
| `10` | `CA_PINNING_NOT_ENABLED` |

The codes of the signer program are listed in [Signing with a key in a KMS or an HSM](#signing-with-a-key-in-a-kms-or-an-hsm). The other codes are listed in [Automation](automation.md#exit-codes), and what to do for each in [Troubleshooting](troubleshooting.md).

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

## projects keys

The signing keys and the signing profiles of a project. A project signs one file for each active signing profile: `jws.b64` with its ES256 key for apps built with SDK 8 and earlier, and `jws.es512.b64` with its ES512 key for apps built with SDK 9.

### projects keys list

```bash
trustpin-cli projects keys list <organization-id> <project-id> [--require-ready <profile>] [--output json]
```

Shows each signing key (algorithm and fingerprint) and each signing profile (state, readiness, and the version of its file).

| Readiness | Meaning |
|---|---|
| `registered` | The key is registered. The profile is not active: nothing is published with the key |
| `active_unpublished` | The profile is active. The published version has no file for it yet |
| `active_distributing` | The file of the published version is stored. Not every CDN has it yet |
| `active_ready` | Every CDN serves the file of the published version |
| `frozen` | The file stays at its last version |

With `--require-ready <profile>` the command exits with code 4 (`PROFILE_NOT_READY`) unless that profile is `active_ready`. Use it in a release pipeline before you ship an app built with SDK 9:

```bash
trustpin-cli projects keys list $ORG_ID $PROJECT_ID --require-ready es512-v1
```

### projects keys register

```bash
trustpin-cli projects keys register <organization-id> <project-id> \
  [--private-key <path>] --private-key-es512 <path> [--public-key-es512 <path>] [--confirm <project-id>] [--output json]
```

Proposes the ES512 (P-521) key of a **BYOK** project. For a cloud project, add the key in the TrustPin console.

| Flag | Description |
|---|---|
| `-k, --private-key` | Path to the current ES256 private key, a PEM file. This key vouches for the new key. Required for a project that has an ES256 key. Not used for the first key of a project that has none |
| `--private-key-es512` | Path to the new ES512 (P-521) private key, an unencrypted PEM file |
| `--public-key-es512` | Path to the new public key, a PEM file. Optional: when given, it must be the public half of `--private-key-es512` |
| `--confirm <project-id>` | The confirmation when no person can type the project name |

**A project that has an ES256 key.** The command signs one statement with the two keys and sends the new public key and the two signatures. No private key leaves your computer.

The proposal is not a registration:

1. The command prints the fingerprint of the proposed key.
2. An owner or admin of the organization compares that fingerprint and approves the key in the TrustPin console, in the project settings.
3. The owner or admin then activates SDK 9 signing in the console.
4. Run `projects sign` with `--private-key-es512` to publish the ES512 file.

**The first key of a project with the ES512 key only.** A BYOK project that was created with the ES512 key only has no key at first, and it cannot publish. Give `--private-key-es512` alone:

```bash
trustpin-cli projects keys register <organization-id> <project-id> --private-key-es512 key-es512.pem
```

The new key signs the statement, which proves that you hold its private half. No key vouches for the first key of a project. Then:

1. The command prints the fingerprint of the proposed key.
2. An owner or admin compares that fingerprint and approves the key in the TrustPin console, in the project settings.
3. The key is active from the approval. Run `projects sign` with `--private-key-es512` to publish.

The command stops with `KEY_ALREADY_REGISTERED` when the project has its ES512 key already. It stops with `CHALLENGE_NOT_FOR_THIS_PROJECT` (exit code 2) when the answer of the API names another project than the one you confirmed: nothing is signed.

A proposal that is not approved expires after 7 days. A registered key cannot be changed, replaced or removed.

Create a P-521 key with OpenSSL:

```bash
openssl ecparam -name secp521r1 -genkey -noout -out key-es512.pem
chmod 600 key-es512.pem
```

## Signing with a key in a KMS or an HSM

For a BYOK project whose private keys stay in a key management service or a hardware security module, give a **signer program** in place of the key files:

```bash
trustpin-cli projects sign <organization-id> <project-id> --signer ./my-signer.sh [--signer-mode digest] [--signer-timeout 10m]
trustpin-cli projects attestation sign <organization-id> <project-id> --signer ./my-signer.sh
trustpin-cli projects keys register <organization-id> <project-id> --signer ./my-signer.sh --public-key-es512 public-es512.pem
```

| Flag | Description |
|---|---|
| `--signer <program>` | Path to the program that signs. It replaces `--private-key` and `--private-key-es512`: the two cannot be given together |
| `--signer-mode message\|digest` | What the program signs. `message` (default): the program hashes the signing input itself. `digest`: the program signs the digest that the CLI gives, and does not hash again |
| `--signer-timeout <duration>` | How long the program may take for one signature, for example `30s` or `10m`. Default `2m`, from `1s` to `24h`. `0` is refused: there is no value for "no limit". Use a longer time for an HSM that waits for a person to approve |

The CLI holds no private key. For each signature that it needs, it runs the program one time:

1. The program gets one **signing request**, a JSON object, on standard input.
2. The program prints the **signature** on standard output and exits with code 0.
3. The CLI verifies the signature with the public key of the project. A signature that does not verify stops the command, and nothing is published.

A run of `projects sign` for a project with two active signing profiles asks for two signatures: one with the ES256 key for `jws.b64`, and one with the ES512 key for `jws.es512.b64`. `projects keys register` asks for one signature with each key that signs a proof, and needs `--public-key-es512` because the CLI cannot read the new public key from a key that it does not hold.

**The signing request.** It has exactly these members:

| Member | Value |
|---|---|
| `request` | The number `1`: the version of this form |
| `kind` | `configuration`, `attestation-policy` or `key-registration` |
| `org`, `project` | The organization ID and the project ID |
| `version` | The version of the configuration or of the policy. Absent for a key registration |
| `profile` | The signing profile of the file: `legacy-es256` or `es512-v1`. Absent for a key registration and for an attestation policy |
| `alg` | `ES256` or `ES512` |
| `fingerprint` | The key that must sign: the SHA-256 of its public key (DER SubjectPublicKeyInfo), in lowercase hexadecimal |
| `payload_sha256` | The SHA-256 of the payload segment, in lowercase hexadecimal |
| `signing_input` | The exact bytes to sign, in base64url |
| `sign` | `message` or `digest` |
| `digest` | Only with `sign: digest`: the hash of the signing input (SHA-256 for ES256, SHA-512 for ES512), in base64url |

```json
{"request":1,"kind":"configuration","org":"<org-id>","project":"<project-id>","version":7,"profile":"es512-v1","alg":"ES512",
 "fingerprint":"…","payload_sha256":"…","signing_input":"…","sign":"digest","digest":"…"}
```

Use `alg` and `fingerprint` to select the key. Sign only with the key that the request names.

**The signature.** Print it in base64 or base64url, on one line. Two forms are accepted:

- the fixed-length form: `r` then `s`, 64 bytes for ES256 and 132 bytes for ES512;
- DER, as OpenSSL and AWS KMS give it. The CLI reads DER strictly and converts it.

**The two modes.** With `message` the program signs `signing_input` and hashes it itself. With `digest` the program signs `digest` as it is. A program that hashes the digest one more time gives a signature that does not verify: the command then stops with `SIGNER_SIGNATURE_INVALID`. Use `digest` for a service that limits the size of a message.

**What the program gets.** It runs with the environment of the CLI, without `TRUSTPIN_API_TOKEN` and `TRUSTPIN_MASTER_PASSWORD`. What it writes to standard error is shown to you. One signature can take 2 minutes at most; `--signer-timeout` changes this limit. At the limit the CLI stops the program. A program that your program started (for example the command of your HSM) can run on after that: make your program stop it, if that matters to you.

**Examples.** Two scripts are in [`docs/signer-examples`](signer-examples/):

- [`signer-openssl.sh`](signer-examples/signer-openssl.sh) signs with key files and OpenSSL, in the two modes. Use it to see the protocol, and replace its two signing commands with the call of your service.
- [`signer-aws-kms.sh`](signer-examples/signer-aws-kms.sh) signs with AWS KMS in `digest` mode. It needs a KMS key of spec `ECC_NIST_P256` for ES256 and one of spec `ECC_NIST_P521` for ES512, and the permissions `kms:Sign` and `kms:GetPublicKey`.

| Error code | Exit code | Meaning |
|---|---|---|
| `SIGNER_NOT_FOUND` | 7 | The program cannot be run |
| `SIGNER_FAILED` | 8 | The program exited with an error, or gave no signature in the time limit (`--signer-timeout`, default 2 minutes) |
| `SIGNER_OUTPUT_INVALID` | 8 | The output is not a signature in one of the two forms |
| `SIGNER_SIGNATURE_INVALID` | 8 | The signature does not verify with the key of the project |
| `SIGNER_NOT_FOR_CLOUD_KEYS` | 4 | TrustPin holds the keys of the project: the master password opens them |
| `INVALID_FLAGS` | 4 | `--signer` was given together with a key file, `--signer-mode` has another value, `--signer-timeout` is out of range, or one of the two was given without `--signer` |

## projects jws

Fetch the currently **published** JWS configuration from the CDN — the exact payload your mobile apps are fetching.

```bash
trustpin-cli projects jws <organization-id> <project-id> \
  [--profile <profile>] [--verify [--public-key <path> | --app-config <path>]] [--decode] [--output-file <path>]
```

| Flag | Description |
|---|---|
| `--profile` | The signing profile whose file is read: `legacy-es256` (`jws.b64`, for SDK 8 and earlier) or `es512-v1` (`jws.es512.b64`, for SDK 9). Default: the newest active profile of the project |
| `--verify` | Verify the signature of the file. See the three modes below |
| `--public-key` | With `--verify`: a public key that you give, as a PEM file or as the base64 text that the console shows |
| `--app-config` | With `--verify`: a `TrustPin-Info.plist` (XML) or `trustpin.json` file. The command verifies with the key that the app trusts |
| `--decode` | Decode and display the JWS header and payload |
| `--output-file` | Save the raw JWS to a file |

`--verify` first applies the rules that need no key, and then verifies the signature with one of these keys:

| Mode | Key | Use |
|---|---|---|
| Default | The public key of the project for that profile, from the authenticated API | Everyday checks |
| `--public-key <file>` | A public key that you give | A check that trusts neither a CDN nor the API |
| `--app-config <file>` | The key in an app configuration file: `PublicKeys.es512` of `TrustPin-Info.plist` or `public_keys.es512` of `trustpin.json` (`PublicKey` or `public_key` for `legacy-es256`) | Release gates: the check uses exactly the key that the app will trust |

The command gets no key from a CDN. With `--app-config` the command fails when the file holds no key for the profile, which catches an app that was built before its key was configured. For a profile that has no published file, `--verify` fails with `NOT_PUBLISHED`.

A release gate for an app built with SDK 9:

```bash
trustpin-cli projects jws $ORG_ID $PROJECT_ID --profile es512-v1 --verify --app-config ios/TrustPin-Info.plist > /dev/null
```

`--verify` and `--decode` refuse a configuration whose header carries a `fido` member, whatever its value: WebAuthn signing is no longer supported. A file is signed in one form only: `jws.b64` with ES256 and a raw 64-byte signature, `jws.es512.b64` with ES512 and a raw 132-byte signature.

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

Manage a project's app attestation policy: the file your self-hosted attestation verifiers load from the TrustPin CDN (`attest.jws.b64`, or `attest.jws.es512.b64` once the policy is signed with the ES512 key). Attestation is set up, and published for the first time, in the TrustPin console; disabling, re-enabling and the go-live checklist stay there too. It is available for cloud-key and BYOK projects.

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
  [--private-key <path>] [--private-key-es512 <path>] [--password-stdin] [--dry-run] [--jws-out <file>] [--output json] \
  [--signer <program> [--signer-mode message|digest] [--signer-timeout <duration>]]
```

| Flag | Description |
|---|---|
| `-k, --private-key` | Path to a PEM private key file — required for BYOK projects while the policy is signed with the ES256 key |
| `--private-key-es512` | Path to the ES512 (P-521) private key, an unencrypted PEM file — required for BYOK projects once the policy is signed with the ES512 key |
| `--password-stdin` | Read the master password from the first line of standard input |
| `-p, --password` | **Deprecated.** Master password as an argument — visible in the process list and shell history. Use `TRUSTPIN_MASTER_PASSWORD` or `--password-stdin` |
| `--dry-run` | Sign and verify locally without publishing — nothing is uploaded |
| `--jws-out` | Also write the signed policy to a file, for `attestation publish` |
| `--signer <program>`, `--signer-mode`, `--signer-timeout` | Sign with a program, for keys that stay in a KMS or an HSM (BYOK projects). In place of the key files. See [Signing with a key in a KMS or an HSM](#signing-with-a-key-in-a-kms-or-an-hsm) |

Signs the current policy version with the project key, checked against the project's public key first, and publishes it. The status is checked before the key is loaded: a disabled project, or one still waiting for its first publish in the console, fails without asking for a password. When the current version is already published, the command succeeds with `Version N is already published - nothing to sign`.

**Signing with ES512.** The attestation settings say what the policy is signed with (`signing` in `attestation get --output json`). While TrustPin signs policies with the ES256 key, nothing changes. Once it signs them with the ES512 key:

- The policy is signed with the registered ES512 key of the project. Its `kid` is the project identifier followed by `-es512`. The API publishes it as `attest.jws.es512.b64`, which verifier 2.0.0 and later read.
- A cloud project opens the ES512 key with the master password. A BYOK project gives `--private-key-es512`; `--private-key` is ignored.
- A project without a registered ES512 key stops with `ATTESTATION_ES512_KEY_REQUIRED` (exit code 4) before a password is asked for. Add the key first.
- A policy that was published with ES256 must be published again, as a new version: a version is published one time only. While the published version is the current one, the command stops with `ATTESTATION_NEW_VERSION_REQUIRED` (exit code 4). Open App attestation in the console and make a new version with the same policy. Then run the command again: it signs the new version with the ES512 key. The same applies in the other direction, when TrustPin signs policies with ES256 again.
- In the JSON output, `signature.algorithm` is `ES512`.
- The API gives the ES512 policy to sign only to CLI 9.1 and later. An older CLI is refused: the message says that the policy needs TrustPin CLI 9.1 or later.

A project that has the ES512 key only cannot publish a policy while TrustPin still signs policies with ES256: the command stops with `ES512_ATTESTATION_UNAVAILABLE`.

### projects attestation config

```bash
trustpin-cli projects attestation config <organization-id> <project-id> [--raw]
```

Prints the payload of the current version exactly as it is to be signed, in the response envelope (`data.payload`), or alone with `--raw`. To sign it with your own tooling, sign it unchanged as a compact JWS with the header `{"alg": "ES256", "typ": "trustpin-attest-policy+jwt", "kid": "tprn::project::<org-id>::<project-id>-key"}`. When the attestation settings name ES512 (`data.signing` in `attestation get --output json`), sign it with the ES512 key of the project and the header `{"alg": "ES512", "typ": "trustpin-attest-policy+jwt", "kid": "tprn::project::<org-id>::<project-id>-es512"}`.

### projects attestation publish

```bash
trustpin-cli projects attestation publish <organization-id> <project-id> --jws <file | -> [--output json]
```

Publishes a policy signed by `attestation sign --jws-out` or by your own signer. The signature is checked against the project's public key before the upload; the API also requires the signed version to be the current one and newer than the published one. A policy signed by your own signer must contain every field of the payload `attestation config --raw` returned, including `false` values and empty lists; the API refuses one with a field missing. A policy whose header carries a `fido` member, whatever its value, is refused before the upload (`INVALID_JWS`, exit code 4): WebAuthn signing is no longer supported. A policy signed with ES512 is accepted when the project signs its policy with its ES512 key: the header then carries `alg` `ES512` and the `kid` that ends in `-es512`, and the signature is checked against the ES512 public key of the project. An `alg` other than `ES256` or `ES512` is refused before the project is read.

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
