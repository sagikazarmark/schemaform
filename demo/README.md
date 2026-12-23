# Schemaform demo

A docs-by-example gallery for `schemaform` and `schemaform-dioxus`.

## Run locally

From the repository root:

```console
devenv up demo:serve
```

This builds the stylesheet, then starts the `demo:assets` watcher and the
`demo:serve` app on the first available port from 8080. Open the URL printed
by `dx`. The [demo module](_devenv.nix) provides `dx`, `wasm-bindgen` and
`wasm-opt` for the versions pinned in `Cargo.lock`.

Run [demo recipes](justfile) as `just demo <recipe>` from the repository root
or `just <recipe>` here. Without devenv, install Rust with the
`wasm32-unknown-unknown` target, a wasm-capable Clang, Node.js, npm and Just,
then run these commands from `demo/`:

```console
cargo install dioxus-cli --version 0.7.10 --locked
just build-assets
just serve
```

For live CSS rebuilding, run `just watch-assets` in another terminal.

### Desktop

After `just build-assets`, open the same pages in the platform's WebView with:

```console
just serve --platform desktop
```

`dx build --platform desktop` writes the executable under
`target/dx/demo/debug/<os>/app/`. The platform is a Cargo feature: `default`
selects `web`, so `dx serve`, `cargo test`, and the CI checks are web
builds, and `--platform desktop` swaps in `desktop`. On Linux the WebView is
WebKitGTK and `wry` links GTK 3, WebKitGTK 4.1, libsoup 3, OpenSSL, and libxdo;
the repository's `devenv` shell provides them. macOS (WKWebView) and Windows
(WebView2) need nothing beyond the system WebView. The examples report adapter
failures with `form operation failed: …` on standard error, which `dx serve`
shows in its log.

Desktop is not covered by any automated check. What a person verifies there,
and when, is the repository's
[desktop smoke checklist](../testing/desktop-smoke.md).

## Native tests

`just demo test` from the repository root builds the CSS and runs the native
tests with `cargo test --locked`. The examples' tests sit
beside the examples; the `schemaform_daisyui` component's tests live in
`tests/schemaform_daisyui/` rather than in the component directory, so what a
`dx components add` install would copy ships no test code.

Those tests, and the browser check below, are split in two groups along one
line: what asserts the **adapter's contract** through the daisyUI package as a
real consumer (`tests/schemaform_daisyui/contract.rs`, the `contract-*`
Playwright scenarios) stays with schemaform when the component moves to its
registry; what asserts the **component's own presentation** (the other test
modules, the `presentation-*` scenarios) moves with it. The first group is how
schemaform is tested end to end against a renderer that owns its whole
presentation. It comes with a coupling to accept: once the component is
consumed from the registry at a pinned revision, a breaking change in
`schemaform-dioxus` fails this workspace's build until the registry catches
up — which is the signal a consumer test is for.

## Browser check

The daisyUI form and the arrays page have a Playwright + axe check in `e2e/`:
it opens `/daisyui` (and the RTL variant) and `/arrays` from the built bundle,
runs axe-core at named checkpoints in both site themes with zero violations
allowed, and verifies finding-summary focus-to-target and presence repair on the
daisyUI-rendered controls and add, insert, move, and remove with their focus and
announcements on the daisyUI-rendered arrays. [CI](../.github/workflows/ci.yaml)
runs it as `Demo / E2E` on pushes to `main` and on every pull request, so a
change to the demo or to `schemaform-dioxus` (which the demo builds from the
workspace) is covered. To run it yourself, from the repository root in the
`devenv` shell:

```console
just demo build
just demo e2e
```

`e2e/README.md` lists the checkpoints and how to run the script against a
locally served app.

## Cloudflare

`just demo build` bundles the web app into `demo/dist/public` and packages it
with the locked Cloudflare CLI and Wrangler. The site uses static assets with
an `index.html` fallback for client-side routes. From `demo/`, run
`npm exec -- cf dev` to serve the built site locally.

With Cloudflare authentication configured (the root `.env.dist` lists the
account setting), deploy the build or create a named preview from `demo/`:

```console
npm exec -- cf deploy --prebuilt
npm exec -- cf previews deploy --preview-name my-preview
```

The [Deploy workflow](../.github/workflows/deploy.yaml) runs independently
of CI. Each deployment runs `just demo bundle` to build its own static assets.
The deploy jobs authenticate via Cloudflare STS (GitHub OIDC). Pushes to `main`
deploy to production. For same-repository pull requests opened by people,
the preview job updates `pr-<number>` and posts its links in a PR comment.

## Project layout

- `src/examples/` contains the small runnable components shown in the gallery.
- `src/pages/` adds explanation and quotes each example's exact source.
- `src/components/` contains the responsive shell and documentation UI, plus
  the `dx components` members: `button`, `checkbox`, `field`, `input`,
  `native_select`, `radio_group`, and `select` copied verbatim from the
  `dioxus-daisyui-components` registry at a pinned revision, and
  `schemaform_daisyui`, the daisyUI control renderer, structure bundle
  (collection and shell), and finding presenter built on them (see its README).
  They are committed; CI never runs `dx components add`.
- `src/lib.rs` exposes those modules as a library so that `tests/` can mount
  them; `src/main.rs` only launches the app. `tests/schemaform_daisyui/` holds
  the component's native tests.
- `style.css` is the Tailwind and daisyUI input that `just build-assets` compiles
  into `assets/style.css`. It imports `src/forms.css`, the daisyUI theme for
  the `schemaform-*` class hooks of the built-in structure no renderer seam
  exists for yet (layouts, groups, tabs, and the built-in controls): daisyUI's
  component classes applied to the hooks with `@apply`, plus the few rules a
  class cannot express (the tab buttons, the checkbox row, and the opt-out a
  form inside `[data-schemaform-unstyled]` uses to render with no theme).
  Arrays, the form shell, and the finding summary are not in it; every gallery
  page renders those through the `schemaform_daisyui` seams. `style.css` also
  darkens the light theme's `error` colour, which daisyUI ships too light to
  pass as text.
- `e2e/` is the Playwright + axe check for the daisyUI form and the arrays
  page, its own npm project with exact pins (see its README).

The gallery covers generated controls compiled from a data schema, homogeneous
arrays with stable item identity rendered as daisyUI cards through the
collection seam, authored UI schemas with layouts and tabs, validation and
submission outcomes, a form whose controls, arrays, shell, and finding summary
are daisyUI-rendered through the renderer seams with the remaining built-in
structure themed through its class hooks (in both site themes, with a
right-to-left variant and an unstyled built-in comparison of the same
definition and baseline), and a playground for editing a data schema and UI
schema side by side with the rendered form.
