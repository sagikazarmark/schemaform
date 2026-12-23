# Schemaform

[![CI](https://img.shields.io/github/actions/workflow/status/sagikazarmark/schemaform/ci.yaml?style=flat-square&label=CI)](https://github.com/sagikazarmark/schemaform/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fapi.scorecard.dev%2Fprojects%2Fgithub.com%2Fsagikazarmark%2Fschemaform%2F&query=%24.score&label=OpenSSF%20Scorecard&style=flat-square)](https://securityscorecards.dev/viewer/?uri=github.com/sagikazarmark/schemaform/)
[![crates.io](https://img.shields.io/crates/v/schemaform?style=flat-square)](https://crates.io/crates/schemaform)
[![docs.rs](https://img.shields.io/docsrs/schemaform?style=flat-square)](https://docs.rs/schemaform)
[![Rust version](https://img.shields.io/crates/msrv/schemaform?style=flat-square)](https://crates.io/crates/schemaform)

**Turn trusted JSON Schema into editable forms at runtime, in plain Rust or [Dioxus](https://dioxuslabs.com).**

When the fields in your application depend on a schema you load at runtime,
compile it once and reuse the definition. The core tracks edits and validates
the data. The optional Dioxus adapter renders accessible, unstyled HTML.

[Live demo](https://schemaform-demo.dioxus.cc/) · [Examples](demo/README.md) · [Documentation](docs/README.md) · [API reference](https://docs.rs/schemaform/0.10.0/schemaform/)

[![The Schemaform playground showing a JSON schema alongside its generated profile form](docs/images/preview.png)](https://schemaform-demo.dioxus.cc/playground)

## Features

- 🧩 **Reusable definitions** — Resolve Draft 2020-12 references and named anchors from resources you supply in memory.
- ✍️ **Precise edits** — Keep unfinished input separate from JSON and distinguish missing, null, empty and incompatible values.
- 🔢 **Exact numbers** — Preserve integer and decimal literals through editing and validation.
- 📋 **Stable rows** — Insert, move and remove array items without losing focus or mixing up duplicate values.
- 🔎 **Structured findings** — Locate validation failures and attach server feedback to the exact data revision it describes.
- 📤 **Two submission paths** — Require a validated snapshot or save a draft with its outstanding findings.
- 🎨 **Custom presentation** — Arrange controls with a UI schema, translate messages or plug in your own Dioxus widgets.

## Crates

| Crate | Description | Version | Documentation |
|---|---|---|---|
| [`schemaform`](crates/schemaform/README.md) | Compile schemas, edit data and prepare submissions without a UI framework | [![crates.io](https://img.shields.io/crates/v/schemaform?style=flat-square)](https://crates.io/crates/schemaform) | [![docs.rs](https://img.shields.io/docsrs/schemaform?style=flat-square)](https://docs.rs/schemaform) |
| [`schemaform-dioxus`](crates/schemaform-dioxus/README.md) | Render a compiled form in a client-side Dioxus app | [![crates.io](https://img.shields.io/crates/v/schemaform-dioxus?style=flat-square)](https://crates.io/crates/schemaform-dioxus) | [![docs.rs](https://img.shields.io/docsrs/schemaform-dioxus?style=flat-square)](https://docs.rs/schemaform-dioxus) |

## Quick start

Use an [application-trusted schema](#security-considerations). Either crate
changes how `serde_json` decodes some [float fields](#numeric-decoding)
throughout your build. In a Rust binary project, add the core for this
checkout's `0.10` release line:

```bash
cargo add schemaform@0.10 serde_json@1
```

In `src/main.rs`, edit one required field and print the validated data:

```rust
use schemaform::{FormDefinition, SubmissionOutcome};
use serde_json::json;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let definition = FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "required": ["name"],
        "properties": {
            "name": { "type": "string", "title": "Name", "minLength": 1 }
        }
    }))?;

    let mut form = definition.create_form(json!({ "name": "Ada" }))?;
    let name = form
        .node(form.view().root())
        .and_then(|root| root.children().next())
        .expect("the name control should exist");
    form.user().input_text(name, "Grace")?;

    let (_, outcome) = form.prepare_submission().into_parts();
    match outcome {
        SubmissionOutcome::Ready(snapshot) => println!("{}", snapshot.form_data()),
        SubmissionOutcome::Blocked(blockers) => {
            eprintln!("blocked by {} finding(s)", blockers.iter().count());
        }
    }
    Ok(())
}
```

```bash
cargo run
```

You should see `{"name":"Grace"}`. Try replacing `"Grace"` with `""` to
trigger `minLength` and block submission. To edit the name in a browser,
follow the [Dioxus quick start](crates/schemaform-dioxus/README.md#quick-start).

## Examples

| Example | What to try | Run from the repository root |
|---|---|---|
| [Core](crates/schemaform/examples/quickstart.rs) | Inspect the nodes that changed after each edit | `cargo run -p schemaform --example quickstart` |
| [Draft](crates/schemaform/examples/advisory_submission.rs) | Keep invalid data and inspect parse findings | `cargo run -p schemaform --example advisory_submission` |
| [Dioxus gallery](demo/README.md) | Edit data and UI schemas in the playground | `devenv up demo:serve` |

The [live demo](https://schemaform-demo.dioxus.cc/) also shows generated
controls, arrays and daisyUI widgets. See [local setup](demo/README.md#run-locally)
for prerequisites, stylesheet generation and instructions without `devenv`.

## Documentation

| I want to… | Start here |
|---|---|
| Check whether a schema can be edited | [Capability boundary](#capability-boundary) |
| Set defaults and offer multiple choices | [Editing form data](crates/schemaform/docs/forms.md) |
| Diagnose validation failures or save drafts | [Validation and submission](crates/schemaform/docs/validation.md) |
| Arrange fields and tabs | [UI schema](#ui-schema) |
| Replace widgets or translate messages | [Custom controls](crates/schemaform-dioxus/docs/controls.md) · [Localization](crates/schemaform-dioxus/docs/localization.md) |

See the [documentation index](docs/README.md) for all guides and the [glossary](CONTEXT.md) for form terminology.

## Platform support

| Platform | Support | Notes |
|---|---|---|
| Native Rust | Supported | Synchronous core, no Dioxus dependency |
| Browser (WASM) | Supported | Core and client-side adapter tested in a real DOM |
| Desktop WebView | Unverified | [Manual results](testing/desktop-smoke.md#results) cover some WebKitGTK interactions; no automated WebView run or desktop size gate |
| Mobile WebView | Unverified | Shared adapter code path, no runtime evidence |
| SSR and hydration | Unsupported | Mount `SchemaForm` on the client |

Focus and rejected-write recovery are asynchronous. They need a Dioxus
`Document` provider and, on the web, a content security policy that permits
`'unsafe-eval'`. See the [adapter requirements](crates/schemaform-dioxus/README.md#platform-support)
and [desktop demo instructions](demo/README.md#desktop).

## Compatibility

This checkout uses `0.10.0` of both crates and declares Rust `1.92` as the
minimum. Use matching crate versions. The adapter requires Dioxus `0.7.10`
or a compatible `0.7` release. Badges track published versions; see
[GitHub releases](https://github.com/sagikazarmark/schemaform/releases) for changes since `0.10.0`.

## Capability boundary

Start with a non-null fixed-object root. Use strings, booleans, numbers,
integers, finite choices, constants, null-only values, nested fixed objects
and at most one homogeneous array per root-to-leaf branch. Object items
can contain nested objects but no arrays.

Scalars and fixed-object properties may accept null. An optional nullable
object preserves absence, `null`, `{}` and populated objects separately.
Nullable arrays and nullable object items block strict compilation.

`title` and `description` supply labels and help. A `default` can seed
creation or repair; [seeding at form creation](crates/schemaform/docs/forms.md#defaults)
is opt-in. Open objects preserve and validate undeclared members. Unsupported editing
produces located findings. Strict compilation rejects blockers; [lenient
analysis](crates/schemaform/docs/validation.md#diagnose-unsupported-editing)
exposes the affected region without weakening validation or gated submission.

### Numeric decoding

Both crates require `serde_json/arbitrary_precision` for the whole build.
Neither exposes a switch to disable it. Tagged, untagged and flattened types
with float fields, or default-on-error wrappers around them, can **fail to
decode or silently drop** those fields. [Test your decoder and protect exact values](crates/schemaform/README.md#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build).

## UI schema

Use an optional [UI schema](demo/src/examples/ui_schema.rs) to combine
`control`, `auto`, `stack`, `grid`, `group`, `tabs` and `text`. Version 1
supports explicit generation, inline item templates, element IDs, localizable
text and item labels, exact widgets, finding presenters and exact-URI extensions.

The [v1 meta-schema](ui-schema-v1.schema.json) and [fixtures](crates/schemaform/tests/fixtures/ui-schema-v1/)
freeze accepted documents and their framework-neutral meaning independently
of crate SemVer. This guarantee excludes component and DOM structure, IDs,
classes, attributes, styling, breakpoints, focus, ARIA and accessibility fixes.

## Security considerations

- Trust the data schema and its resources before evaluation. The core
  meta-validates schemas, denies implicit I/O and enforces structural limits,
  but does not bound hostile CPU or regex workloads.
- `readOnly` blocks user edits, including descendant edits. `writeOnly`
  keeps canonical values out of the built-in DOM, not out of host code,
  validation or submissions. Treat custom renderers as trusted code.
- Your application must authorize operations and protect secrets, storage
  and transport. Validate submitted data again at the server boundary.

## Limitations

Use a [collection renderer](crates/schemaform-dioxus/docs/structure.md#collections)
for array rows. The adapter rejects array-level widgets at binding, but
preflights inline item templates and allows custom item controls. A
[multiple choice](crates/schemaform-dioxus/docs/controls.md#multiple-choice)
is a leaf control and accepts widgets. Browser latency and runtime memory
have no calibrated guarantees.

## Related projects

| Project | Description |
|---|---|
| [`dioxus-field`](https://github.com/sagikazarmark/dioxus-field) | Supplies the field binding and metadata conventions used by the demo renderer |
| [`dioxus-daisyui-components`](https://github.com/sagikazarmark/dioxus-daisyui-components) | Supplies the widgets used in the demo's [daisyUI renderer](demo/src/components/schemaform_daisyui/README.md) |

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
