# Schemaform

[![OpenSSF Scorecard](https://api.securityscorecards.dev/projects/github.com/sagikazarmark/schemaform/badge?style=flat-square)](https://securityscorecards.dev/viewer/?uri=github.com/sagikazarmark/schemaform)
[![crates.io](https://img.shields.io/crates/v/schemaform?style=flat-square)](https://crates.io/crates/schemaform)
[![docs.rs](https://img.shields.io/docsrs/schemaform?style=flat-square)](https://docs.rs/schemaform)

**Runtime JSON Schema forms for [Dioxus](https://dioxuslabs.com): a
framework-neutral form engine plus an accessible browser adapter.**

Schemaform builds forms whose structure is discovered at runtime from
application-trusted JSON Schema Draft 2020-12 documents. The repository contains
two packages: the Dioxus-free `schemaform` core and the client-side
`schemaform-dioxus` adapter.

| Package | What it does |
| --- | --- |
| [`schemaform`](crates/schemaform/README.md) | Compiles a data schema into a reusable definition, owns canonical form data and edit state, validates every accepted change, and prepares immutable submission snapshots. No Dioxus dependency. |
| [`schemaform-dioxus`](crates/schemaform-dioxus/README.md) | Renders a definition as accessible, unstyled semantic HTML in a Dioxus browser client-side-rendered application, with renderer, finding presenter, localization, and extension seams. |

## Features

- **Runtime compilation:** Draft 2020-12 data schemas compile into an immutable
  definition tree, including local references, caller-supplied in-memory
  resource graphs, canonical `$id` values, relative cross-resource references,
  and named anchors. Resource retrieval is denied.
- **Scalar controls:** strings, arbitrary-precision numbers and integers,
  booleans, finite choices, nullable scalars, null-only values, and constants.
  Missing, null, empty, compatible, and incompatible states are preserved and
  repaired through explicit operations rather than render-time mutation.
- **Fixed objects:** nested objects, optional and nullable properties with
  explicit presence actions, open objects that preserve and validate undeclared
  members, and compatible `allOf` branches that contribute controls,
  requiredness, constraints, and provenance without merging schema documents.
- **Homogeneous arrays:** opaque per-item identity, including for duplicate
  values, with identity-targeted append, insert-before, remove, and move
  operations. Row state, findings, focus, and DOM identity follow the logical
  item when indices shift.
- **Validation and findings:** structured findings carry stable keyword codes,
  instance and schema locations, and code-specific parameters. Host-supplied
  external findings are replaced by source at an exact data revision under
  finite count and byte limits. Submission returns either every structured
  blocker or one immutable data/revision/fingerprint snapshot.
- **Annotations:** `title` and `description` become accessible label and help
  text; `readOnly` removes user mutation authority including for descendants;
  `writeOnly` keeps canonical values out of the DOM while offering explicit
  replacement. Defaults apply only when a user explicitly creates or repairs a
  value.
- **Optional UI schema:** stable version 1 of the complete vocabulary — all
  seven elements, explicit generation, inline item templates, element IDs,
  localizable text and item labels, exact widgets, finding presenters, and
  exact-URI extensions.
- **Explicit capability boundaries:** unsupported editing semantics produce
  located, typed capability findings instead of being guessed or silently
  omitted. Strict compilation blocks; lenient analysis renders the region
  without weakening validation or submission gates.

## Status

Both packages are published on crates.io and share one version; see the
[GitHub releases](https://github.com/sagikazarmark/schemaform/releases) for
what changed in each release. Browser latency and runtime-memory calibration
remain future work, and no release makes a quantitative claim for either.

Browser CSR is the tested platform. A desktop WebView runs the same adapter
code path, and the evidence for it is the manual
[desktop smoke checklist](testing/desktop-smoke.md): a person runs the demo as
a desktop application and records, per WebView and dated, whether focus and
resynchronisation reach the WebView. Nothing automated drives a WebView, and the
desktop binary has no artifact-size gate.

## Quick Start

Compile a trusted data schema, edit through the core engine, and prepare a
submission snapshot:

```rust
use schemaform::{FormDefinition, SubmissionOutcome};
use serde_json::json;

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
    .expect("the generated name control should exist");

form.user().input_text(name, "Grace")?;

let (_transition, outcome) = form.prepare_submission().into_parts();
match outcome {
    SubmissionOutcome::Ready(snapshot) => {
        assert_eq!(snapshot.form_data(), &json!({ "name": "Grace" }));
    }
    SubmissionOutcome::Blocked(blockers) => {
        eprintln!("blocked by {} finding(s)", blockers.iter().count());
    }
}
# Ok::<(), Box<dyn std::error::Error>>(())
```

Render the same definition in a Dioxus browser application:

```rust
use dioxus::prelude::*;
use schemaform::FormDefinition;
use schemaform_dioxus::{RenderConfiguration, SchemaForm, use_form};
use serde_json::json;

#[component]
fn App() -> Element {
    let definition = use_hook(|| FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "required": ["name"],
        "properties": {
            "name": { "type": "string", "title": "Your name" }
        }
    })).expect("the trusted data schema should compile"));
    let form = use_form(definition, json!({ "name": "Ada" }))
        .expect("the form should be created");
    let form_to_bind = form.clone();
    let bound = use_hook(move || RenderConfiguration::default()
        .bind(&form_to_bind)
        .expect("the built-in renderer should bind"));

    rsx! {
        SchemaForm {
            form: bound,
            on_submit: move |snapshot: schemaform::SubmissionSnapshot| {
                println!("{}", snapshot.form_data());
            },
            on_error: move |error| eprintln!("form operation failed: {error}"),
        }
    }
}
```

See each package README for compiler options, error tables, custom renderers,
and localization.

## Capability Boundary

The first release supports a non-null fixed-object root containing supported
scalars, nested fixed objects, and one homogeneous array per root-to-leaf
branch. Fixed-object array items may contain nested fixed objects but not
arrays.

Scalar controls and fixed-object properties may accept null. An optional
nullable object preserves absence, `null`, `{}`, and populated objects as
distinct states. Nullable arrays and nullable object items remain
capability-blocking. Schema-valued additional properties and pattern
properties warn when the declared projection is fixed, and block when they are
required to determine the editable members.

Ordinary open fixed objects (omitted `additionalProperties` or `true`) report an
informational capability finding for hosts. The default adapter omits it from
reader-facing presentation; undeclared members are preserved and validated.

Homogeneous array composition and collection actions stay adapter-owned, so the
Dioxus adapter rejects array-level widget requests during render binding while
still preflighting inline item templates. Eligible item controls may use custom
renderers. This adapter boundary does not change the stable UI-schema v1 wire
format or headless compilation semantics.

Data schemas must be application-trusted. The core meta-validates schemas,
denies implicit I/O, and applies finite structural limits, but does not contain
hostile evaluator workloads.

Depending on either package enables `serde_json/arbitrary_precision` for every
`serde_json` user in the build; the exact number model requires it and neither
package offers a feature to turn it off. Hosts that decode their own wire
protocol from text into tagged, untagged, or flattened types with float fields,
or through default-on-error wrappers around them — which may then fail to decode
or silently drop those fields — should read
[what changes and how to guard against it](crates/schemaform/README.md#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build).

## UI Schema

The optional UI-schema path implements stable version 1 of the complete
vocabulary. The [v1 meta-schema](ui-schema-v1.schema.json) and its
accepted/rejected fixtures freeze accepted JSON documents and their
framework-neutral headless meaning independently of crate SemVer.

That promise does not freeze DOM or component structure, HTML shape or
identity, IDs, classes, data attributes, CSS, styling, breakpoints, focus or
ARIA implementation details, or future accessibility corrections.

## Demo

The docs-by-example Dioxus application in [`demo/`](demo/README.md) covers
generated controls, authored UI schemas, homogeneous arrays, and a live schema
playground. Start the app and stylesheet watcher from the repository root:

```bash
devenv up demo:serve
```

For the platform's WebView, see [Desktop](demo/README.md#desktop).

## Domain Language

The public form terms used by this project are defined in
[`CONTEXT.md`](CONTEXT.md). The glossary describes the domain contract without
documenting private module or backend layout.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
