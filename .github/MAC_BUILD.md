# Mac preview publishing on standard public runners

Maintainer only. Players do not need a token, a compiler, or this workflow. The game source remains in the private ClassicGL repository.

## One-time authorization

1. Open [fine-grained personal access tokens](https://github.com/settings/personal-access-tokens/new). Create a token with a short expiration, resource owner `antfeeber`, **only select repositories** → `ClassicGL`, and repository permission **Contents: Read-only** (Metadata comes automatically). Do not grant write permissions or access to all private repositories.
2. In [ClassicGL-Players environments](https://github.com/antfeeber/ClassicGL-Players/settings/environments), create the environment `mac-preview`. Under deployment branches and tags, select only the `main` branch. Keep write and workflow-edit access to this repository restricted to trusted maintainers.
3. Within that environment, add an **environment secret** named `CLASSICGL_SOURCE_READ_TOKEN` and paste the generated token **directly in GitHub**. Never send it in chat, commit it, or paste it into an issue. Revoke and replace it if exposed or expired.

## Build and publish

Open [Build Mac player previews](https://github.com/antfeeber/ClassicGL-Players/actions/workflows/mac-player-preview.yml), click **Run workflow**, select `main` and the desired architecture (both by default), then start the workflow.

The workflow resolves a single private testing commit, compiles independently on standard native Intel and Apple Silicon Mac runners, executes native tests, validates the relocated app and stages the ZIP/update manifest. It refuses stale revisions, publishes only successfully validated player files to the [public releases page](https://github.com/antfeeber/ClassicGL-Players/releases), and does not need any paid private hosted runner, third-party Mac provider, or private repository write token. The public repository's job token publishes releases; the private repository token is used only for reading the source. No Actions log artifacts or compiler caches are uploaded. Public job logs omit private compiler, packaging and checkout diagnostics. Full debugging, when necessary, must be performed in a trusted private environment. Builds are manually dispatched; there is no recurring build or pull-request execution.

A successful native build is not a substitute for actual gameplay testing. These preview applications are ad-hoc signed and not notarized. If only one architecture passes, only that architecture's package is released. Failed builds leave previously published packages unchanged.
