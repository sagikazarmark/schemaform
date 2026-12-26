set lazy
set default-list
set ignore-comments

# The demo app: `just demo <recipe>`, or `just <recipe>` in demo/.
mod demo

# Run the CI jobs.
ci: ci-lib demo::ci

# Check the library workspace.
ci-lib: fmt clippy test doc audit deny

# Check formatting.
fmt:
    cargo fmt --all --check

# Run clippy.
clippy:
    cargo clippy --workspace --all-targets --all-features --locked -- --deny warnings

# Run the native test suite.
test:
    cargo test --workspace --all-features --locked

# The runner instruments the whole test binary in memory: with less than about 4 GiB free, set
# CARGO_PROFILE_TEST_DEBUG=0 CARGO_PROFILE_DEV_DEBUG=0 (only panic backtraces lose line numbers).
# NO_HEADLESS=1 serves the suite for the interaction matrix instead (see testing/README.md).
[doc("Run the browser suite in Firefox (wasm-bindgen-test-runner, geckodriver).")]
[env("RUSTFLAGS", "--cfg schemaform_test_validation_faults")]
test-browser:
    CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUNNER="$(command -v wasm-bindgen-test-runner)" \
    GECKODRIVER="$(command -v geckodriver)" \
        cargo test --locked --target wasm32-unknown-unknown -p schemaform-dioxus --test browser_csr

# Build the documentation.
[env("RUSTDOCFLAGS", "--deny warnings")]
doc:
    cargo doc --workspace --all-features --no-deps --locked

# Audit Cargo.lock for vulnerable crates.
audit:
    cargo audit

# Check dependency advisories, bans, licenses and sources.
deny:
    cargo deny --workspace --all-features --locked check
