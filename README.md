# deploy-to-sf-action

A reusable GitHub Action that deploys a Salesforce metadata repo (mdapi or SFDX source format) to any org. Zero hosted infrastructure — runs on GitHub-hosted runners.

> Companion to **[deploy-to-sf](../deploy-to-sf)** (the hosted-button flavor). Use this one when your end-users are developers comfortable with a GitHub UI; use deploy-to-sf when they're business users who just want to click a badge.

## What the operator (you) maintains

Just this repo. Publish it once to GitHub as e.g. `your-handle/deploy-to-sf-action@v1`. Tag releases. That's it.

No SPA. No Worker. No Connected App. No database. No cost.

## What the repo owner adds

A single workflow file in their repo:

```yaml
# .github/workflows/deploy.yml
name: Deploy to Salesforce
on:
  workflow_dispatch:
    inputs:
      instance_url:
        description: "Your Salesforce instance (e.g. https://orgfarm-x.my.salesforce.com)"
        required: true
      ref:
        description: "Branch or tag to deploy"
        required: false
        default: "main"

jobs:
  deploy:
    runs-on: ubuntu-latest
    permissions: { contents: read }
    steps:
      - uses: actions/checkout@v4
        with: { ref: ${{ inputs.ref }} }
      - uses: your-handle/deploy-to-sf-action@v1
        with:
          instance_url: ${{ inputs.instance_url }}
          manifest: package.xml          # optional, default: package.xml
          test_level: NoTestRun           # optional, default: NoTestRun
          verify: "true"                  # optional, default: "true"
```

A README badge:

```markdown
[![Deploy to Salesforce](https://img.shields.io/badge/Deploy_to-Salesforce-00A1E0?style=for-the-badge&logo=salesforce)](https://github.com/OWNER/REPO/actions/workflows/deploy.yml)
```

## How the end-user deploys

1. Click the badge → goes to the workflow's GitHub Actions page.
2. Click **Run workflow**.
3. Paste their org URL, click Run.
4. Action prints a **device-flow login URL + 8-digit code** in the log.
5. They open the URL, paste the code, log in. The runner sees the token within seconds.
6. Action runs `sf project deploy start` against their org. Log streams live.
7. On finish, the Action runs `listMetadata` to verify components actually landed (the silent-drop check).

No GitHub Pages, no Cloudflare, no Connected App, no callback URL. The Salesforce CLI's built-in `device` login flow does everything.

## Action inputs

| Input | Required | Default | Notes |
|---|---|---|---|
| `instance_url` | yes | — | Target org URL (login.salesforce.com, test.salesforce.com, or My Domain) |
| `manifest` | no | `package.xml` | Path to package.xml. If absent, falls back to source-dir deploy of `force-app` |
| `test_level` | no | `NoTestRun` | `NoTestRun` / `RunSpecifiedTests` / `RunLocalTests` / `RunAllTestsInOrg` |
| `tests` | no | — | Space-separated test class names when `test_level=RunSpecifiedTests` |
| `verify` | no | `true` | Run post-deploy `listMetadata` check |
| `dry_run` | no | `false` | Validate-only (no commit) |
| `cli_version` | no | latest | Pin `@salesforce/cli` version |

## Files in this repo

| File | What it is |
|---|---|
| `action.yml` | Composite Action manifest |
| `deploy.sh` | The actual deploy script (called by action.yml) |
| `verify.mjs` | Post-deploy `listMetadata` verifier |
| `example-consumer/.github/workflows/deploy.yml` | What a repo owner copies into their repo |

## How auth works

The Action uses the Salesforce CLI's **`sf org login device`** flow — server-side, no callback URL, no Connected App owned by you. The user visits `https://login.salesforce.com/setup/connect` on their phone, types the 8-digit code, approves. The runner gets a session token scoped to that one job, which evaporates when the job ends.

Security model:
- Token lives only inside the runner for the duration of the job.
- No secrets stored anywhere.
- No third-party Connected App — uses the **Salesforce CLI's pre-registered public Connected App** (`PlatformCLI`), which is the same one developers use for `sf org login web`.

## Limits

- The visitor needs a GitHub account to click "Run workflow" (or be able to fork the repo).
- Cold-start: GitHub Actions runner provisioning is ~30–60s.
- Long deploys (multi-hour orgs) may hit GitHub's 6h job limit — bump to a self-hosted runner if so.

## Testing locally

```bash
cd deploy-to-sf-action
SF_MANIFEST=../package.xml SF_VERIFY=true \
GITHUB_ACTION_PATH=$(pwd) GITHUB_OUTPUT=/tmp/gh-out \
bash ./deploy.sh
```
