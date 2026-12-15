---
layout: default
title: Automation & CI/CD
---

# Automation & CI/CD

[Home](index.md) · [Commands](commands.md) · **Automation & CI/CD** · [Troubleshooting](troubleshooting.md)

The CLI is designed for unattended use: every command supports JSON output, credentials can come from environment variables, and exit codes are stable and documented.

## Environment variables

Skip `trustpin-cli configure` entirely by exporting credentials — ideal for CI runners and containers. Set variables take precedence over the configuration file; an empty one counts as unset:

```bash
export TRUSTPIN_API_BASE_URL=https://api.trustpin.cloud
export TRUSTPIN_API_TOKEN=tp_your_token_here
```

Alternatively, the CLI reads `~/.trustpin/cli/config.properties`:

```properties
TRUSTPIN_API_BASE_URL=https://api.trustpin.cloud
TRUSTPIN_API_TOKEN=tp_your_token_here
```

## JSON output

Pass `--output json` to any command for machine-readable output. Every response has the same envelope:

```json
{
  "status": "success",
  "operation": "projects-list",
  "data": { }
}
```

```bash
# Parse with jq
trustpin-cli projects list --output json | jq -r '.data.projects[].name'

# Assert success in scripts
if trustpin-cli user info --output json | jq -e '.status == "success"' > /dev/null; then
  echo "Credentials are valid"
fi
```

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success |
| `1` | Configuration error (CLI not configured) |
| `2` | API error |
| `3` | Authentication error |
| `4` | Validation error (bad arguments or input) |
| `5` | Resource not found |
| `6` | Key error |
| `7` | File error |
| `8` | Cryptography error |
| `9` | Cancelled by user |
| `10` | Permission error |
| `99` | Unexpected error |

## Batch operations

```bash
# Get details for every project
PROJECT_IDS=$(trustpin-cli projects list --output json | jq -r '.data.projects[].id')

for id in $PROJECT_IDS; do
  trustpin-cli projects get "$ORG_ID" "$id" --output json | jq -r '.data.project.name'
done
```

## GitHub Actions example

A workflow that extracts a pin from a certificate, upserts it into a project, and signs and publishes the configuration:

```yaml
name: Deploy Certificate Pinning
on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install TrustPin CLI
        run: |
          eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
          brew tap trustpin-cloud/trustpin
          brew trust trustpin-cloud/trustpin
          brew install trustpin-cli

      - name: Extract certificate pin
        id: pins
        run: |
          SPKI_PIN=$(openssl x509 -in cert.pem -pubkey -noout | \
            openssl pkey -pubin -outform der | \
            openssl dgst -sha256 -binary | \
            base64)
          EXPIRES=$(openssl x509 -in cert.pem -noout -enddate | \
            cut -d= -f2 | \
            xargs -I{} date -d "{}" -u +%Y-%m-%dT%H:%M:%SZ)
          echo "spki_pin=$SPKI_PIN" >> $GITHUB_OUTPUT
          echo "expires=$EXPIRES" >> $GITHUB_OUTPUT

      - name: Update certificate pin
        env:
          TRUSTPIN_API_TOKEN: ${{ secrets.TRUSTPIN_API_TOKEN }}
        run: |
          trustpin-cli projects upsert \
            ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }} \
            --domain api.example.com \
            --pin spki-sha256:${{ steps.pins.outputs.spki_pin }} \
            --expires ${{ steps.pins.outputs.expires }} \
            --output json

      - name: Sign and publish configuration
        env:
          TRUSTPIN_API_TOKEN: ${{ secrets.TRUSTPIN_API_TOKEN }}
          TRUSTPIN_MASTER_PASSWORD: ${{ secrets.MASTER_PASSWORD }}
        run: |
          trustpin-cli projects sign \
            ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }}
```

## Scheduled maintenance: pruning expired pins

Expired pins accumulate as certificates rotate. A scheduled job can prune them safely — `cleanup` is idempotent and never removes domains:

```yaml
name: Prune expired pins
on:
  schedule:
    - cron: "0 6 * * 1"   # Mondays 06:00 UTC

jobs:
  cleanup:
    runs-on: ubuntu-latest
    steps:
      - name: Install TrustPin CLI
        run: |
          eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
          brew tap trustpin-cloud/trustpin
          brew trust trustpin-cloud/trustpin
          brew install trustpin-cli

      - name: Remove expired pins
        env:
          TRUSTPIN_API_TOKEN: ${{ secrets.TRUSTPIN_API_TOKEN }}
          TRUSTPIN_MASTER_PASSWORD: ${{ secrets.MASTER_PASSWORD }}
        run: |
          REMOVED=$(trustpin-cli projects cleanup \
            ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }} \
            --output json | jq '.data.removed_pins')

          if [ "$REMOVED" -gt 0 ]; then
            trustpin-cli projects sign \
              ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }}
          fi
```

A cleanup that changes an issuer or root policy (`removed_ca_authorizations` above 0, or a domain in
`switched_to_strict_leaf`) changes the pinning policy digest: such a project needs a reviewed
`--ca-policy-digest` before it is signed, so this job leaves it for a person to publish.

## Tips for automated signing

- For **cloud-key** projects, set `TRUSTPIN_MASTER_PASSWORD` from your secret store (or pipe the password to `--password-stdin`) to avoid the interactive prompt. Do not pass it with `--password`: arguments show up in the process list and in logs.
- For **BYOK** projects, write the PEM key from your secret store to a temporary file, pass it with `--private-key`, and delete it afterwards. Once the signing profile `es512-v1` is active, pass the ES512 (P-521) key too, with `--private-key-es512`: see [BYOK projects that publish for SDK 9](#byok-projects-that-publish-for-sdk-9).
- Use CLI 9.1 or later in every pipeline that signs for a project that publishes for SDK 9. The API refuses an older CLI for such a project.
- `projects upsert` and `projects cleanup` only stage changes — a pipeline is not done until `projects sign` succeeds.
- A non-zero exit from `projects sign` means the run did not confirm a publication. `PUBLICATION_UNCONFIRMED` (exit code 2) means the API accepted the upload without confirming it: check with `projects get` before signing again. The codes of `sign` are listed in [Commands](commands.md#exit-codes-of-sign).
- For a project with an issuer or root policy, keep the approved pinning policy digest in configuration you control and pass it with `--ca-policy-digest`; never read it from an API response in the same run. A run without the matching digest exits 4 (`CA_POLICY_DIGEST_REQUIRED` or `CA_POLICY_DIGEST_MISMATCH`) and signs nothing. The digest is also required when the published configuration is not available. A routine leaf-pin refresh keeps the digest.
- Use `projects sign --dry-run` to obtain the digest for review. A dry run shows the signed JWS only when a real run with the same flags would publish it; otherwise `data.would_need` lists what that run still needs, or why it would be refused.
- A configuration with an issuer- or root-policy domain and no unexpired leaf pin, or one larger than SDKs before 8.0.0 load, is never signed (`CA_LEAF_PIN_REQUIRED`, `CONFIGURATION_TOO_LARGE_FOR_OLDER_SDKS`, exit 4). The confirmation flags of earlier releases are deprecated and have no effect; a pipeline that passes them keeps running.
- Do not run two pipelines for the same project at the same time. The API accepts one publish or domain change per project at a time; the CLI retries briefly, then fails with `PUBLISH_IN_PROGRESS`, `PUBLISH_CONFLICT` or `PROJECT_CHANGE_IN_PROGRESS` (see [Troubleshooting](troubleshooting.md)).
- Use `projects jws --verify` as a post-deploy check that the published configuration is live and correctly signed. It verifies with the public key of the project from the authenticated API, with a key you give (`--public-key`), or with the key in the app configuration (`--app-config`). It never gets a key from a CDN.

## BYOK projects that publish for SDK 9

A project publishes one file for each active signing profile: `jws.b64` (signing profile `legacy-es256`, ES256 key) for apps built with SDK 8 and earlier, and `jws.es512.b64` (signing profile `es512-v1`, ES512 key) for apps built with SDK 9. `projects sign` signs every file of the project in one run, so a BYOK pipeline gives the two keys once `es512-v1` is active. Store the P-521 key as a second secret:

```yaml
      - name: Sign and publish configuration
        env:
          TRUSTPIN_API_TOKEN: ${{ secrets.TRUSTPIN_API_TOKEN }}
          PROJECT_KEY_PEM: ${{ secrets.TRUSTPIN_PROJECT_KEY_PEM }}
          PROJECT_KEY_ES512_PEM: ${{ secrets.TRUSTPIN_PROJECT_KEY_ES512_PEM }}
        run: |
          umask 077
          KEY_FILE="$RUNNER_TEMP/key.pem"
          KEY_ES512_FILE="$RUNNER_TEMP/key-es512.pem"
          trap 'rm -f "$KEY_FILE" "$KEY_ES512_FILE"' EXIT
          printf '%s\n' "$PROJECT_KEY_PEM" > "$KEY_FILE"
          printf '%s\n' "$PROJECT_KEY_ES512_PEM" > "$KEY_ES512_FILE"
          trustpin-cli projects sign \
            ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }} \
            --private-key "$KEY_FILE" --private-key-es512 "$KEY_ES512_FILE"
```

- Without `--private-key-es512`, a run for a project whose `es512-v1` profile is active stops with `MISSING_PRIVATE_KEY_ES512` (exit code 4) and publishes nothing.
- A key that the run does not need is not used: before `es512-v1` is active, the run signs `jws.b64` only. When `legacy-es256` is frozen in the console, the run signs `jws.es512.b64` only and ignores `--private-key`.
- A project created with the ES512 key only has no ES256 key: give `--private-key-es512` only.
- The CLI refuses a key file that other users can read, hence `umask 077`.

**Release gate.** Do not ship an app built with SDK 9 before each CDN serves `jws.es512.b64` for the published version. `--require-ready` exits with code 4 (`PROFILE_NOT_READY`) until then:

```bash
trustpin-cli projects keys list "$ORG_ID" "$PROJECT_ID" --require-ready es512-v1

# Optional: verify the published file with the key that the app trusts
trustpin-cli projects jws "$ORG_ID" "$PROJECT_ID" --profile es512-v1 --verify --app-config ios/TrustPin-Info.plist > /dev/null
```

### Keys in a KMS or an HSM

When the private keys stay in a key management service or a hardware security module, give a signer program with `--signer` in place of the two key files. The CLI runs the program one time for each signature (one for `jws.b64`, one for `jws.es512.b64`) and verifies each signature with the public key of the project before it publishes. With AWS KMS, copy the example program [`signer-aws-kms.sh`](signer-examples/signer-aws-kms.sh) into your repository and use it in `digest` mode:

```yaml
      - name: Sign and publish configuration (AWS KMS)
        env:
          TRUSTPIN_API_TOKEN: ${{ secrets.TRUSTPIN_API_TOKEN }}
          TRUSTPIN_KMS_KEY_ES256: ${{ vars.TRUSTPIN_KMS_KEY_ES256 }}   # key spec ECC_NIST_P256
          TRUSTPIN_KMS_KEY_ES512: ${{ vars.TRUSTPIN_KMS_KEY_ES512 }}   # key spec ECC_NIST_P521
        run: |
          trustpin-cli projects sign \
            ${{ vars.ORG_ID }} ${{ vars.PROJECT_ID }} \
            --signer ./signer-aws-kms.sh --signer-mode digest --signer-timeout 5m
```

The job needs AWS credentials with `kms:Sign` and `kms:GetPublicKey` on the two keys. The program gets the environment of the CLI without `TRUSTPIN_API_TOKEN` and `TRUSTPIN_MASTER_PASSWORD`. One signature may take 2 minutes by default; `--signer-timeout` gives more time, up to `24h`, for an HSM that waits for a person to approve. [`signer-openssl.sh`](signer-examples/signer-openssl.sh) shows the protocol with key files. The signing request and the error codes are in [Commands](commands.md#signing-with-a-key-in-a-kms-or-an-hsm).

## Publishing attestation policies

`projects attestation update` stores a policy kept in your repository, and `projects attestation sign` publishes it. `sign` succeeds without signing when the current version is already published, so the pair is safe to run on every merge:

```bash
trustpin-cli projects attestation update "$ORG_ID" "$PROJECT_ID" --file attestation.json
trustpin-cli projects attestation sign "$ORG_ID" "$PROJECT_ID" --private-key "$KEY_FILE" --output json
```

Once TrustPin signs attestation policies with the ES512 key, a BYOK project signs its policy with `--private-key-es512 "$KEY_ES512_FILE"` (`--private-key` is then ignored), or with `--signer`. The policy is then published as `attest.jws.es512.b64`. A policy version is published one time only: when the published version was signed with the other algorithm, `sign` stops with `ATTESTATION_NEW_VERSION_REQUIRED` until a new version is made in the console.

A full GitHub Actions workflow, signing in one job and publishing from another, and the error codes are in the [attestation DevOps guide](https://github.com/trustpin-cloud/cloud-console-cli/blob/main/DEVOPS_ATTESTATION.md).

> **Note on certificate renewals:** if your certificate authority generates a new key pair on renewal (AWS ACM does, for example), SPKI pins change with every renewal. Automate the upsert-and-sign flow around your renewal events, and consider keeping both the old and new pins active during rollover so apps have time to fetch the updated configuration.
