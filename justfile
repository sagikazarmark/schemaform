set ignore-comments := true

# List the recipes.
[private]
default:
    @just --list --unsorted

# Run the CI jobs (the demo's included; deploying it is not).
ci: fmt clippy test package doc audit deny demo-test demo-build demo-accessibility

# Check formatting.
fmt:
    cargo fmt --all --check

# Run clippy.
clippy:
    cargo clippy --workspace --all-targets --locked -- --deny warnings

# Run the native test suite.
test:
    cargo test --workspace --locked

# `cargo publish` without uploading, as the Release workflow packages: catches files missing from
# a package and dev-dependencies that `cargo publish` strips. It skips the `publish = false` crates.
[doc("Build the published crates from their packaged sources.")]
package:
    cargo publish --dry-run --workspace --locked

# Build the documentation, denying rustdoc warnings.
[env("RUSTDOCFLAGS", "--deny warnings")]
doc:
    cargo doc --workspace --no-deps --locked

# Audit Cargo.lock for vulnerable crates.
audit:
    cargo audit

# Check advisories, bans, licenses and sources.
deny:
    cargo deny --locked check

# The runner instruments the whole test binary in memory: with less than about 4 GiB free, set
# CARGO_PROFILE_TEST_DEBUG=0 CARGO_PROFILE_DEV_DEBUG=0 (only panic backtraces lose line numbers).
# NO_HEADLESS=1 serves the suite for the interaction matrix instead (see the README).
[doc("Run the browser suite in Firefox (wasm-bindgen-test-runner, geckodriver).")]
[env("RUSTFLAGS", "--cfg schemaform_test_validation_faults")]
test-browser:
    CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUNNER="$(command -v wasm-bindgen-test-runner)" \
    GECKODRIVER="$(command -v geckodriver)" \
        cargo test --locked --target wasm32-unknown-unknown -p schemaform-dioxus --test browser_csr

# Build the demo's stylesheet (Tailwind CSS and daisyUI) into demo/assets.
[working-directory("demo")]
demo-css:
    npm ci
    npm run build

# Run the demo's native tests (the gallery's data schemas and the `schemaform_daisyui` tests).
[working-directory("demo")]
demo-test: demo-css
    cargo test --locked

# Build the demo's web bundle into demo/dist (dist/public is what the Worker serves).
[working-directory("demo")]
demo-build: demo-css
    dx bundle --release --platform web --debug-symbols false --out-dir dist

# Drive the daisyUI-rendered pages of the built demo (`just demo-build`) in Chromium and hold them
# to zero axe violations (see demo/e2e/README.md). The browsers come from the devenv shell, at the
# Playwright version demo/e2e/package-lock.json pins.
[doc("Run the demo's accessibility check against the built bundle.")]
[working-directory("demo/e2e")]
demo-accessibility:
    npm ci
    node daisyui.mjs --site ../dist/public --out artifacts

# Deploy the built demo (`just demo-build`) to Cloudflare, with CLOUDFLARE_ACCOUNT_ID and
# CLOUDFLARE_API_TOKEN from the environment.
[doc("Deploy the built demo to production.")]
[working-directory("demo")]
demo-deploy:
    wrangler deploy

# Upload the built demo (`just demo-build`) as a preview version under the `pr-<number>` alias,
# without deploying it, and print wrangler's version-upload entry (JSON, with `preview_url` and
# `preview_alias_url`). Needs the same environment as `demo-deploy`.
[doc("Upload the built demo as a pull request preview.")]
[working-directory("demo")]
demo-preview pull_request commit:
    #!/usr/bin/env bash
    set -euo pipefail

    tag="$(cut -c1-7 <<<"{{ commit }}")"
    output="$(mktemp)"
    trap 'rm -f "$output"' EXIT

    WRANGLER_OUTPUT_FILE_PATH="$output" wrangler versions upload \
        --tag "$tag" \
        --message "Preview for PR #{{ pull_request }} ($tag)" \
        --preview-alias "pr-{{ pull_request }}" >&2

    jq --compact-output --exit-status 'select(.type == "version-upload")' "$output"
