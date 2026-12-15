---
layout: default
title: Troubleshooting
---

# Troubleshooting

[Home](index.md) · [Commands](commands.md) · [Automation & CI/CD](automation.md) · **Troubleshooting**

## Debug flags

Three global flags help diagnose problems, available on every command:

```bash
# Verbose: config file location, API URLs, HTTP status codes
trustpin-cli projects list --verbose

# Debug output
trustpin-cli user info --debug

# Log full HTTP requests and responses
trustpin-cli projects list --log-http
```

Example verbose output:

```text
$ trustpin-cli projects list --verbose
Checking configuration...
Config file: /Users/you/.trustpin/cli/config.properties
Configuration is valid
Using API Base URL: https://api.trustpin.cloud
Making request: GET https://api.trustpin.cloud/projects
HTTP Success: GET https://api.trustpin.cloud/projects (200)
```

## Common issues

### "CLI is not configured"

Run the configure flow, or set the environment variables:

```bash
trustpin-cli configure
# or
export TRUSTPIN_API_TOKEN=tp_your_token_here
```

Use `--verbose` on any command to see which config file the CLI is reading.

### Invalid API token (exit code 3, HTTP 401/403)

Check that your token starts with `tp_` and hasn't been revoked, then reconfigure:

```bash
trustpin-cli configure --api-token tp_your_new_token
```

`trustpin-cli user info` is the quickest way to verify credentials.

### HTTP errors (404, 500, …)

Run the failing command with `--verbose` to see the exact request and status:

```text
$ trustpin-cli projects get <org-id> <project-id> --verbose
❌ HTTP Error: GET https://api.trustpin.cloud/projects/...
   Status: 404 Not Found
```

A 404 on `projects get` usually means the organization ID and project ID are swapped or belong to a different organization. Find the right IDs with `trustpin-cli user info` (organization) and `trustpin-cli projects list` (project).

### Two jobs changed or published the same project at once

The API lets one request at a time publish a project or change its domains. The CLI waits and tries again a few times by itself. If the other request is still running after that, or it published first, the command fails with exit code 2 and one of these codes (`error_code` with `--output json`):

| Error | Command | What to do |
|---|---|---|
| `PUBLISH_IN_PROGRESS` | `projects sign` | Another publish is still running and nothing was uploaded: run the command again |
| `PUBLISH_CONFLICT` | `projects sign` | The project already has this version or a newer one published: run `projects sign` again, which signs the current configuration |
| `PROJECT_CHANGE_IN_PROGRESS` | `projects upsert`, `projects refresh-certs`, `projects cleanup` | Another request is changing the project and nothing was changed: run the command again |

To avoid this in CI, do not run two pipelines for the same project at the same time (in GitHub Actions, give the jobs a shared `concurrency` group).

### Signing for SDK 9: ES512 keys and signing profiles

A project that publishes for apps built with SDK 9 signs `jws.es512.b64` with its ES512 key, next to `jws.b64` for older apps, or in place of it. These errors are specific to that setup (`error_code` with `--output json`):

| Error | Command | Exit | What to do |
|---|---|---|---|
| `CLI_UPGRADE_REQUIRED` | `projects sign`, `projects config`, `projects attestation sign`, `projects attestation config` | 2 | The API refuses this CLI for the project. The message gives the reason and the version of the CLI. The project publishes for SDK 9, and each publication needs one file for each active signing profile; or its attestation policy is signed with the ES512 key. Only CLI 9.1 and later do this. Upgrade (`brew upgrade trustpin-cli`), check with `trustpin-cli --version`, and upgrade every pipeline that signs for the project. `CLI_UPGRADE_REQUIRED` can also come after a configuration change during the run: run `projects sign` again, and if it repeats, upgrade the CLI |
| `MISSING_PRIVATE_KEY_ES512` | `projects sign`, `projects attestation sign` | 4 | A BYOK project publishes for the signing profile `es512-v1`, or signs its attestation policy with the ES512 key, and the run had no ES512 key. Give the P-521 key file with `--private-key-es512`, or a signer program with `--signer` |
| `PROFILE_NOT_READY` | `projects keys list --require-ready` | 4 | The profile is not active, or not every CDN serves its file for the published version. The message gives the readiness: `registered` — an owner or an admin activates SDK 9 signing in the console; `active_unpublished` — run `projects sign`, which publishes the missing file; `active_distributing` — wait a few minutes and run the check again; `frozen` — an owner or an admin resumes the profile in the console; *not a signing profile of this project* — the project has no ES512 key yet: add it in the console, or with `projects keys register` for a BYOK project. Do not release an app built with SDK 9 before the check passes |
| `ATTESTATION_NEW_VERSION_REQUIRED` | `projects attestation sign` | 4 | The published policy was signed with another algorithm than the one the project signs with now, and a policy version is published one time only. Open App attestation in the TrustPin console and save the same policy to make a new version. Then run the command again |

A build of the CLI from source without a version number reports `dev`, and the API accepts it. A build that carries an old version number, such as `1.0.0`, is refused like an old release.

### Signer program (KMS or HSM)

| Error | Exit | What to do |
|---|---|---|
| `SIGNER_FAILED`: *The signer program gave no signature in 2m0s* | 8 | One signature took longer than the time limit, and nothing was published. Give more time with `--signer-timeout`, for example `--signer-timeout 10m` for an HSM that waits for a person to approve. The limit is from `1s` to `24h` |
| `SIGNER_FAILED`: *The signer program failed* | 8 | The program exited with an error. Its standard error is shown above the message. Run the program by hand with the signing request to find the cause |
| `INVALID_FLAGS`: *--signer-timeout is a duration from 1s to 24h* | 4 | The value is out of range. `0` is refused too: there is no value for "no limit" |
| `SIGNER_SIGNATURE_INVALID` | 8 | The signature does not verify with the key of the project. Make sure that the program signs with the key that the request names (`alg` and `fingerprint`), and that `--signer-mode` is the mode that the program expects |

The signing request, the two modes and the example programs are in [Commands](commands.md#signing-with-a-key-in-a-kms-or-an-hsm).

### Homebrew: "Refusing to load formula … from untrusted tap"

Since Homebrew 6.0, third-party taps need a one-time trust approval:

```bash
brew trust trustpin-cloud/trustpin
```

### Homebrew: the tap is now `trustpin-cloud/trustpin`

The tap was previously named `trustpin-cloud/trustpin-cli`. If you added it under that name, move to the new one, so that `brew install trustpin-cli` does not find the formula in two taps:

```bash
brew untap trustpin-cloud/trustpin-cli
brew tap trustpin-cloud/trustpin
brew trust trustpin-cloud/trustpin
```

Update the `tap` and `brew` lines of your Brewfiles and the `brew tap` and `brew trust` lines of your CI scripts the same way.

### Changes not visible in my app

`projects upsert` and `projects cleanup` only stage changes. Check for a version mismatch and publish:

```bash
# Compare stored vs published versions
trustpin-cli projects get $ORG_ID $PROJECT_ID     # warns if unpublished
trustpin-cli projects jws $ORG_ID $PROJECT_ID --decode

# Publish
trustpin-cli projects sign $ORG_ID $PROJECT_ID
```

Apps also cache the configuration — allow for their refresh interval.

### Attestation policy not enforced by my verifiers

`projects attestation update` only stores a new policy version. Check that it is published, and publish it:

```bash
trustpin-cli projects attestation get $ORG_ID $PROJECT_ID    # "Version N is not published yet"
trustpin-cli projects attestation sign $ORG_ID $PROJECT_ID
```

Verifiers fetch the published policy every 5 minutes by default and log `policy updated` with the new `policy_version`.

| Error | What to do |
|---|---|
| *App attestation is not set up for this project* | Set it up in the TrustPin console. Check the organization and project ids too: a wrong project id fails with *Project not found* instead |
| *The first publish must be done in the TrustPin console* | Publish once from the project's attestation page; the CLI can publish every later version |
| *App attestation is disabled for this project* | Re-enable it in the TrustPin console |
| `ATTESTATION_CONFLICT` | Someone changed or published the policy at the same time: run the command again |
| `CLI_UPGRADE_REQUIRED` | The policy is signed with the ES512 key, which needs CLI 9.1 or later: upgrade the CLI (see [Signing for SDK 9](#signing-for-sdk-9-es512-keys-and-signing-profiles)) |
| `VALIDATION_FAILED` | The message names the rejected field, for example `policy.android.apps[0].packageName` |
| `FORBIDDEN` | Editing and publishing need the member role; viewers can only read |

### Network connectivity

```bash
curl -H "Authorization: Bearer $TRUSTPIN_API_TOKEN" https://api.trustpin.cloud/users
```

## Still stuck?

- Check [docs.trustpin.cloud](https://docs.trustpin.cloud)
- Email [support@trustpin.cloud](mailto:support@trustpin.cloud)
