# Testing layout

The `testing/` tree contains test infrastructure and data shared across product
crates, browser targets, or release checks:

- [Business schemas](fixtures/business-schemas/README.md) contains attributed, offline product-path data
  shared by the core and browser suites. It is not a mutation corpus.
- `browser/pack/` generates and verifies browser workloads and evidence.
- `browser/runner/` executes the real product path in WASM.
- `browser/empty-shell/` provides the artifact-size baseline.
- `browser/scripts/` contains the Node and Playwright drivers.
- The [browser workload pack](browser/workload-pack/README.md) is generated, checked-in output. Treat its manifests
  and content-addressed fixtures as immutable release contracts.
- `toolchain/` keeps the Dioxus pin and `rust-version` identical across the
  root, `fuzz/` and `demo/` manifests, which cannot inherit them from one
  workspace, and keeps the demo's platform selection in the Cargo features
  `dx` reads.
- `desktop-smoke.md` is the manual checklist that stands in for an automated
  WebView run: what a person verifies in the desktop demo per WebView, and the
  dated results of each run.

Testing infrastructure that follows ecosystem conventions remains outside this
tree:

- `crates/schemaform-fuzz-harness/` is a workspace crate so native and browser
  tests can replay deterministic fuzz semantics without linking libFuzzer.
- `fuzz/` is the standalone `cargo-fuzz` package, with mutation targets, seed
  corpora, execution profiles, and retained regression evidence.

Generated output under `browser/artifacts/` and `../fuzz/artifacts/` is not
checked in.

The product crates keep ordinary unit and integration tests in Cargo's standard
locations.

## Workspace checks

Run all commands from the repository root. Start with the native workspace checks:

```bash
cargo test --locked --workspace
```

### Library lint rollout

`just clippy` checks all workspace targets with warnings denied. The Dioxus
library also warns on missing public API docs, including its browser-test
observer when `schemaform_test_validation_faults` is set. To measure the
remaining work on the two published libraries without counting test builds
twice, run:

```bash
cargo clippy --locked -p schemaform -p schemaform-dioxus --lib -- -W missing-docs -W clippy::pedantic
```

On Rust 1.100.1 the core reported 329 missing-docs warnings, including 150 in
`lib.rs` and 93 in `ui.rs`. Document those APIs by module before enabling
`missing_docs` on the core library. The pedantic probe reported 516 warnings
in the core and 139 in the adapter. Review return-value contracts (`must_use`)
and document error paths first, then check tests and examples before enabling
`pedantic` across the workspace.

### Browser suite

The browser tracer uses `wasm-bindgen-test-runner` matching the locked
`wasm-bindgen` version, Firefox, and geckodriver. The `devenv` shell provides
all three. [`demo/_devenv.nix`](../demo/_devenv.nix) selects `wasm-bindgen-cli`
from the demo lockfile, so keep `wasm-bindgen` in sync across both workspaces:

```bash
just test-browser
```

which runs:

```bash
RUSTFLAGS="--cfg schemaform_test_validation_faults" \
CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUNNER="$(command -v wasm-bindgen-test-runner)" \
GECKODRIVER="$(command -v geckodriver)" \
cargo test --locked --target wasm32-unknown-unknown \
  -p schemaform-dioxus --test browser_csr
```

The runner instruments the whole test binary in memory; with debug info that
binary is about 180 MiB and the runner's working set exceeds 3 GiB. On a machine
with less than about 4 GiB free, prefix the command with
`CARGO_PROFILE_TEST_DEBUG=0 CARGO_PROFILE_DEV_DEBUG=0` — the suite is unchanged,
only panic backtraces lose line numbers.

The same public-facade corpora run natively and in browser WASM, so the
fixed-object, array, and business-schema qualification suites can be executed
against either target:

```bash
cargo test --locked -p schemaform \
  --test fixed_object_profile_target --test scalar_array_facade \
  --test fixed_object_array_facade --test deferred_shape_projection_target \
  --test business_schema_corpus --test business_schema_product
```

All 20 attributed business-schema fixtures run through the production core
compiler. The 15 in-profile fixtures also create forms, prepare submission, and
mount through the default Dioxus browser adapter without custom renderers; the
five out-of-profile fixtures have exact strict and lenient typed capability
outcomes.

Verify the checked-in browser contracts and replay retained fuzz inputs with:

```bash
cargo run --locked -p browser-workload-pack -- check
cargo test --locked -p schemaform-fuzz-harness
```

### Desktop

The desktop evidence is the [desktop smoke checklist](desktop-smoke.md).
It runs the demo as a desktop application and, per WebView (WebKitGTK,
WKWebView, WebView2), checks by hand that focus after a blocked submission,
summary focus-to-target through a hidden tab panel, every collection affordance,
resynchronisation after a write the core does not keep, and one IME composition
behave as the adapter promises. Results are recorded with a date. The `devenv`
shell provides the Linux WebView build inputs and `xvfb-run` for a headless run;
the checklist lists them and how to observe a WebView without a display:

```bash
just demo build-assets
just demo serve --platform desktop
```

Not covered: no automated WebView run exists — no CI job or Playwright project
opens a WebView — and there is no artifact-size gate for the desktop binary.

### Demo tests

From the repository root in `devenv shell`, run the native tests, build
the gallery and check it in the browser:

```bash
just demo test
just demo build
just demo e2e-production
```

`just demo test` builds the CSS and runs `cargo test --locked`. Example
tests sit beside the examples. The [renderer tests](../demo/tests/schemaform_daisyui/)
live outside the component directory so `dx components add` does not copy
them into consumer apps. The [Playwright and axe checks](../demo/e2e/README.md)
cover the daisyUI form, right-to-left layout and array interactions.

`contract.rs` and the `contract-*` browser scenarios exercise the adapter
through a consumer that controls its own presentation. Keep those checks
with Schemaform if the renderer moves to a registry. A breaking adapter
change should fail against the pinned consumer until the two agree again.
The other native renderer modules and `presentation-*` scenarios test the
component's own presentation and should move with it.

### Continuous integration and release

In the `devenv` shell, run `just ci-lib` for [CI](../.github/workflows/ci.yaml),
`just demo ci` for [Demo / CI](../.github/workflows/demo-ci.yaml), or `just ci`
for both. See the [workspace recipes](../justfile) and
[demo recipes](../demo/justfile) for individual checks.

On pull requests and pushes to `main`, Demo / CI tests the demo natively and runs
Playwright and axe against its release bundle. [Demo / Deploy](../.github/workflows/demo-deploy.yaml)
runs independently of CI and builds its own assets with `just demo bundle`.
It publishes to production on `main` and creates previews for same-repository
pull requests opened by people.

The browser test suite above (`just test-browser`), the interaction matrix,
the artifact-size gate, the evidence archive, the desktop smoke checklist, and
the `fuzz/` targets do not run in CI; run them by hand before cutting a release.
Releases are cut from `main` by dispatching the `Release` workflow, with an
exact version or a patch, minor, or major bump: it bumps the shared workspace
version with [`cargo-release`](https://github.com/crate-ci/cargo-release),
dry-runs `cargo publish`, pushes the release commit and `v{version}` tag
together, publishes both crates to crates.io, and creates the GitHub release.
After a successful release, [Demo / Update](../.github/workflows/demo-update.yaml) refreshes
`demo/Cargo.lock` in a separate commit.

### Browser interaction matrix

The interaction matrix runs the browser-neutral real-DOM suite in every pinned
Chromium, Firefox, and WebKit cell at 320 and 1280 CSS pixels and 100 and 200
percent zoom, injecting pinned `axe-core` at manifest-declared DOM checkpoints.
Start the interactive test server:

```bash
RUSTFLAGS="--cfg schemaform_test_validation_faults" \
NO_HEADLESS=1 \
CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUNNER="$(command -v wasm-bindgen-test-runner)" \
cargo test --locked --target wasm32-unknown-unknown \
  -p schemaform-dioxus --test browser_csr
```

Then run and verify the matrix with the pinned Playwright image and package:

```bash
docker run --rm --network host \
  -e WASM_BINDGEN_TEST_URL=http://127.0.0.1:8000 \
  -v "$PWD:/work" -w /work \
  mcr.microsoft.com/playwright:v1.55.0-noble@sha256:b27e719ecbfef153e13fd24e8341736733bf2658b229677eb21ff57ff5d7fb29 \
  sh -c 'npm ci --ignore-scripts && node testing/browser/scripts/run-browser-interaction-matrix.js'
cargo run --locked -p browser-workload-pack -- \
  verify-interactions testing/browser/artifacts/interaction-observation.json
```

### Artifact size and evidence

The production-artifact size gate is defined by the hashed
`testing/browser/workload-pack/artifact-manifest.json` and enforces fixed caps
of 1536 KiB total Brotli WASM, 512 KiB incremental Brotli WASM over the empty
shell, and 64 KiB total Brotli runtime JavaScript. These byte counts require no
browser, performance hardware, baseline, or calibrated ceiling:

```bash
cargo run --locked -p browser-workload-pack -- verify-artifacts
```

After the interaction matrix and artifact-size gate pass, archive and
independently verify the complete browser evidence set. The archive rejects
missing browser traces and accessibility reports, artifacts, manifest sidecars,
passing conclusions, retries, waivers, dirty source, changed bytes, and
unreferenced objects:

```bash
cargo run --locked -p browser-workload-pack -- \
  archive-evidence testing/browser/artifacts/evidence
cargo run --locked -p browser-workload-pack -- \
  verify-evidence testing/browser/artifacts/evidence
```
