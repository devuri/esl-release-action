# WP Plugin Release

GitHub Action that releases a WordPress plugin.

It builds the plugin ZIP, publishes it to your store, and creates a matching GitHub release. The version is read from the plugin header, and a version that has already been released is skipped.

## Usage

```yaml
name: Release

on:
  pull_request:
    types: [closed]
    branches: [main]
  workflow_dispatch:

permissions:
  contents: write

concurrency:
  group: release-${{ github.repository }}
  cancel-in-progress: false

jobs:
  release:
    if: github.event_name == 'workflow_dispatch' || github.event.pull_request.merged == true
    runs-on: ubuntu-latest

    steps:
      - uses: devuri/esl-release-action@v1
        with:
          product: my-plugin
          package: build/my-plugin.zip
          store-url: ${{ secrets.ESL_STORE_URL }}
          deploy-secret: ${{ secrets.ESL_DEPLOY_SECRET }}
```

## Inputs

| Input           | Required | Default          | Description                          |
|-----------------|----------|------------------|--------------------------------------|
| `product`       | yes      |                  | Product slug in the store            |
| `package`       | yes      |                  | Path of the built plugin ZIP         |
| `store-url`     | yes      |                  | Store URL                            |
| `deploy-secret` | yes      |                  | Store deploy secret                  |
| `php-version`   | no       | `8.1`            | PHP version for the build            |
| `build-command` | no       | `composer zipit` | Builds the ZIP; `composer install` runs first when there is a `composer.json` |
| `github-token`  | no       | `github.token`   | Token for creating the GitHub release |

## Outputs

| Output      | Description                                  |
|-------------|----------------------------------------------|
| `version`   | Plugin version read from the ZIP             |
| `published` | `true` when a new release was published      |

## Setup

Add these in the repository or organisation settings:

- Variable `ESL_STORE_URL`: the store URL, e.g. `https://store.example.com`
- Secret `ESL_DEPLOY_SECRET`: the same value as `ESL_DEPLOY_SECRET` in the store's `wp-config.php`

## Requirements

- The main plugin file, declaring `Plugin Name:` and `Version:`, is at the ZIP root or in one folder (`my-plugin.php` or `my-plugin/my-plugin.php`).
- Pull requests from forks don't release: GitHub doesn't give fork runs access to secrets.
- The store runs [Easy Software License](https://github.com/devuri/esl) with release deploys enabled.

## License

GPLv2 or later.
