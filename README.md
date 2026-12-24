# WP Plugin Release

GitHub Action that releases a WordPress plugin to an [Easy Software License](https://github.com/devuri/esl) store.

It builds the plugin ZIP, reads the version from the plugin header, and publishes it to your store. It can also create a matching GitHub release; that is off by default, so it works alongside release tools such as release-please.

## How it decides

The store decides whether there is anything to deploy. Before uploading, the action asks the store which version of the product it has (its public update check, `GET /wp-json/esl/v1/updates/{product}`) and compares it with PHP's `version_compare()`, the same rule the store uses:

| The store has            | The action                                                   |
|--------------------------|--------------------------------------------------------------|
| No release yet           | Deploys                                                      |
| An older version         | Deploys                                                      |
| The same version         | Skips the deploy with a notice. Bump `Version:` to ship a new build |
| A newer version          | Fails without uploading                                      |

GitHub releases play no part in this, so a release created by another tool never blocks a deploy, and re-running a job never replaces the package behind a version customers already have.

## Usage

Releases are a deliberate action: start one from **Actions → Release → Run workflow**.

```yaml
name: Release

on:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: release-${{ github.repository }}
  cancel-in-progress: false

jobs:
  release:
    # Only release from main, even though the run form lets you pick any branch.
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest

    steps:
      - uses: devuri/esl-release-action@v1
        with:
          product: my-plugin
          package: build/my-plugin.zip
          store-url: ${{ secrets.ESL_STORE_URL }}
          deploy-secret: ${{ secrets.ESL_DEPLOY_SECRET }}
```

### Also create a GitHub release

For repositories with no other release tool, turn on `github-release` and give the workflow write access:

```yaml
permissions:
  contents: write

# ...
      - uses: devuri/esl-release-action@v1
        with:
          product: my-plugin
          package: build/my-plugin.zip
          github-release: 'true'
          store-url: ${{ secrets.ESL_STORE_URL }}
          deploy-secret: ${{ secrets.ESL_DEPLOY_SECRET }}
```

The release is tagged `v<version>`, has the ZIP attached and generated release notes, and:

- an existing release for that tag (from an earlier run or another tool) is left unchanged;
- an existing tag is used only if it points at the commit being released; otherwise the run fails;
- a version with a pre-release part, such as `1.3.0-beta.1`, becomes a GitHub pre-release.

The GitHub release step runs whether or not the store deploy was skipped, so a re-run after a failed release step creates the missing release without uploading the ZIP again.

## Inputs

| Input            | Required | Default          | Description                          |
|------------------|----------|------------------|--------------------------------------|
| `product`        | yes      |                  | Product slug in the store            |
| `package`        | yes      |                  | Path of the built plugin ZIP         |
| `store-url`      | yes      |                  | Store URL                            |
| `deploy-secret`  | yes      |                  | Store deploy secret                  |
| `github-release` | no       | `false`          | `true` to also create a GitHub release. Any other value than `true` or `false` fails the run |
| `github-token`   | no       | `github.token`   | Token for creating the GitHub release; used only when `github-release` is `true` |
| `php-version`    | no       | `8.1`            | PHP version for the build            |
| `build-command`  | no       | `composer zipit` | Builds the ZIP; `composer install` runs first when there is a `composer.json` |

## Outputs

| Output     | Description                                                       |
|------------|-------------------------------------------------------------------|
| `version`  | Plugin version read from the ZIP                                  |
| `deployed` | `true` when this run deployed to the store, `false` when the store already had this version |
| `released` | `true` when this run created the GitHub release                   |

## Setup

Add these in the repository or organisation settings:

- Secret `ESL_STORE_URL`: the store URL, e.g. `https://store.example.com`
- Secret `ESL_DEPLOY_SECRET`: the same value as `ESL_DEPLOY_SECRET` in the store's `wp-config.php`

## Requirements

- The main plugin file, declaring `Plugin Name:` and `Version:`, is at the ZIP root or in one folder (`my-plugin.php` or `my-plugin/my-plugin.php`).
- `Version:` starts with a digit, such as `1.4.0` (not `v1.4.0`).
- The store runs Easy Software License with release deploys enabled, and its update check (`/wp-json/esl/v1/updates/{product}`) is reachable from GitHub's runners.
- Only people with write access to the repository can run the workflow.

## Tests

```bash
bash tests/run.sh
```

The tests run every script against fake `curl` and `gh` commands, so nothing is sent to a store or to GitHub. They need bash, jq, php, zip and unzip.

