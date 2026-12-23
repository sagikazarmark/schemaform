# schemaform-dioxus

[![crates.io](https://img.shields.io/crates/v/schemaform-dioxus?style=flat-square)](https://crates.io/crates/schemaform-dioxus)
[![docs.rs](https://img.shields.io/docsrs/schemaform-dioxus?style=flat-square)](https://docs.rs/schemaform-dioxus)
[![Rust version](https://img.shields.io/crates/msrv/schemaform-dioxus?style=flat-square)](https://crates.io/crates/schemaform-dioxus)

**Render a trusted JSON Schema as an accessible, client-side [Dioxus](https://dioxuslabs.com) form.**

Part of [Schemaform](https://github.com/sagikazarmark/schemaform).
The adapter turns a `FormDefinition` into unstyled semantic HTML. Use the
built-in controls or supply your own widgets, layout and localized messages.

## Quick start

Start with a Rust binary project, the `wasm32-unknown-unknown` target and
Dioxus CLI `0.7.10`. Use only [trusted data schemas](#security-considerations).
Review the [JSON decoding implications](#feature-flags) and
[browser policy requirements](#platform-support) before integrating.

```bash
cargo add schemaform@0.11 schemaform-dioxus@0.11 serde_json@1
cargo add dioxus@0.7.10 --features web
cargo add web-sys@0.3 --features Location
```

`Location` supports the history provider in `dioxus-web` 0.7.10.
In `src/main.rs`, bind the form once and show the submitted JSON:

```rust
use dioxus::prelude::*;
use schemaform::FormDefinition;
use schemaform_dioxus::{RenderConfiguration, SchemaForm, use_form};
use serde_json::json;

fn main() {
    dioxus::launch(App);
}

#[component]
fn App() -> Element {
    let definition = use_hook(|| {
        FormDefinition::compile(json!({
            "$schema": "https://json-schema.org/draft/2020-12/schema",
            "type": "object",
            "additionalProperties": false,
            "required": ["name"],
            "properties": {
                "name": { "type": "string", "title": "Your name" }
            }
        }))
        .expect("the trusted data schema should compile")
    });
    let form = use_form(definition, json!({ "name": "Ada" })).expect("the form should be created");
    let form_to_bind = form.clone();
    let bound = use_hook(move || {
        RenderConfiguration::default()
            .bind(&form_to_bind)
            .expect("the built-in renderer should bind")
    });
    let mut submitted = use_signal(String::new);

    rsx! {
        SchemaForm {
            form: bound,
            on_submit: move |snapshot: schemaform::SubmissionSnapshot| {
                submitted.set(snapshot.form_data().to_string())
            },
            on_error: move |error| eprintln!("form operation failed: {error}"),
        }
        output { "{submitted}" }
    }
}
```

```bash
dx serve --platform web
```

Open the URL printed by `dx`, change **Your name** from Ada to Grace,
and select **Submit**. The output shows `{"name":"Grace"}`. A blocked
submission focuses the finding summary instead of calling `on_submit`.
Set `on_error` to receive adapter failures; otherwise they are dropped.

## Examples

See the [WASM entry point](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/examples/dioxus_quickstart.rs)
for launching directly with `dioxus-web`. Explore the
[live demo](https://schemaform-demo.dioxus.cc/) or [run the gallery locally](https://github.com/sagikazarmark/schemaform/blob/main/demo/README.md).

## Documentation

### Live previews

Use `form.reader().snapshot()` to observe data, validation and blocked edits
without preparing a submission. See [live previews](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/submission.md#live-previews).

### Customization and localization

- [Choose a control renderer and register an exact widget](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/controls.md)
- [Localize messages and present findings](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/localization.md)
- [Browse the `0.11.0` API](https://docs.rs/schemaform-dioxus/0.11.0/schemaform_dioxus/)

### Headless edit hooks

Use the [built-in editing hooks](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/controls.md#headless-edit-hooks)
inside a child component to handle composition, rejected writes and selection.

### Structure renderers

Replace the [shell, fixed objects or collections](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/structure.md)
without taking over row identity, focus or announcements.

### Read-only forms

`FormHandle::set_read_only(true)` keeps the values accessible and disables
editing and submission. See [read-only rendering](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/submission.md#read-only-forms).

### Errors and platform boundary

See [binding, handle errors and submission modes](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/docs/submission.md)
for the difference between operation failures, blocked submissions and
advisory findings. Bind separately for each concurrent view: `BoundForm`
clones share DOM identity.

## Platform support

| Platform | Support | Notes |
|---|---|---|
| Browser (WASM) | Supported | Client-side rendering with real-DOM interaction tests |
| Desktop WebView | Unverified | Partial manual [WebKitGTK results](https://github.com/sagikazarmark/schemaform/blob/main/testing/desktop-smoke.md#results); WKWebView and WebView2 untested |
| Mobile WebView | Unverified | Shared code path, no runtime evidence |
| SSR and hydration | Unsupported | Mount on the client |

The adapter moves focus and restores widget values after rejected writes
using fixed scripts via Dioxus's `document::eval`. Browser tests exercise
these scripts but cannot verify the bridge to a particular WebView.

- The renderer must provide a Dioxus `Document`. `dioxus-web` does behind its
  `document` feature, which is on by default; a host that disables default
  features must enable `document` again, or focus management and
  resynchronisation silently do nothing.
- On the web, `document::eval` runs scripts through `new Function`, so a
  Content-Security-Policy must allow `'unsafe-eval'` for focus management and
  resynchronisation to work. The form otherwise functions without them.
- Focus movement and resynchronisation are asynchronous: they land within a few
  tasks of the triggering interaction rather than before its handler returns.
  A `TargetFocusAction` captures its document when it is created and may be
  invoked from any callback, with or without a Dioxus runtime on the stack.

## Compatibility

Use matching versions of both Schemaform crates. This guide targets `0.11`
with Dioxus `0.7.10` or a compatible `0.7` release. The badges track the
[latest releases](https://github.com/sagikazarmark/schemaform/releases).

### Feature flags

The crate has no public Cargo features. Repository qualification hooks are
enabled through a `--cfg` and cannot be activated through dependency feature
unification or `--all-features`.

Depending on this crate enables `serde_json/arbitrary_precision` for every
`serde_json` user in the build. Both packages require it and Cargo unifies
features per crate. You cannot disable it. Hosts that decode their own wire
protocol from text into
`#[serde(tag = "…")]`, `#[serde(untagged)]`, or `#[serde(flatten)]` types with
float fields, or through default-on-error wrappers around them — which may then
fail to decode or silently drop those fields — should read
[what changes for the host's own decoding and how to guard against it](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/README.md#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build)
in the core README.

## String formats and browser widgets

A string control whose data schema carries a `format` the browser has a widget
for renders that widget, provided the widget writes values of that format. The
built-in string control maps the `format` annotation to the `<input>`'s `type`:

| `format` | `type` |
| --- | --- |
| `email`, `idn-email` | `email` |
| `uri`, `uri-reference`, `iri`, `iri-reference` | `url` |
| `date` | `date` |
| `date-time` | `text`, with an RFC 3339 placeholder |
| `time` | `text`, with an RFC 3339 placeholder |
| anything else, or none | `text` |

A write-only string stays `type="password"` whatever its `format`. Number and
integer controls are unaffected. The mapping is presentation only: the core's
data stays a string, holding exactly what the widget wrote, and `format` remains
the annotation it is under Draft 2020-12's default vocabulary — the core raises
no finding about it, however the value was entered, unless the host asserts that
format when it compiles, in which case a mismatch is an ordinary validation
finding at the control (see
[the core README](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/README.md#format-is-an-annotation-unless-asserted)). The form
element keeps `novalidate`, so the browser's own constraint validation for
`email` and `url` colours the widget but never blocks submission.

`date-time` and `time` get no picker. JSON Schema takes both from RFC 3339,
which requires a zone offset (`2025-01-31T09:30:00Z`, `09:30:00+01:00`), and the
browser's `datetime-local` and `time` widgets write wall-clock values with no
offset and often no seconds. A picker would make a conformant value impossible to
enter. Supplying the offset on the user's behalf was rejected too: it needs the
viewer's time zone, which the adapter otherwise never reads; it is ambiguous
across daylight-saving transitions; and it would rewrite the offset of a value
the form was handed. So both are text inputs whose localized
placeholder (`schemaform.format.date-time.placeholder`,
`schemaform.format.time.placeholder`) shows the shape expected.

A host can change any row, or map a format the table does not list, with
`RenderConfigurationBuilder::format_input_type`:

```rust
use schemaform_dioxus::{InputType, RenderConfiguration};

let configuration = RenderConfiguration::builder()
    // Wall-clock picker; the host adds the offset before the value leaves.
    .format_input_type("date-time", InputType::DateTimeLocal)
    .format_input_type("color", InputType::Color)
    .build();
```

An override is fixed when the form is bound, never reveals a write-only value,
and drops the placeholder when it moves `date-time` or `time` off `text`. A
host that picks `InputType::DateTimeLocal` accepts values with no offset, and
normalising them is then its job.

Custom renderers see the result, not just the annotation:
`control().input_type` is the `InputType` the built-in renders, with the host's
overrides applied, and `control().placeholder` is the localized placeholder, so
a renderer package stays consistent with the built-in and with the host without
copying the table. `control().format` is still the annotation as authored. When
an `allOf` contributes two different formats, it is `None`: no single widget
serves both, so the string is presented as if none were declared.

## Security considerations

Supply trusted data schemas and referenced resources in memory. Structural
limits do not bound hostile evaluator workloads. Treat custom renderers,
presenters, localizers and extension handlers as trusted code. `writeOnly`
controls hide canonical values in the built-in UI, not from host code.

## Limitations

Scalar controls and fixed-object properties may accept null. Nullable arrays
and nullable object items block compilation. The host owns transport,
authentication, retries and pending/success state.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
