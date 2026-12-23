# schemaform

[![crates.io](https://img.shields.io/crates/v/schemaform?style=flat-square)](https://crates.io/crates/schemaform)
[![docs.rs](https://img.shields.io/docsrs/schemaform?style=flat-square)](https://docs.rs/schemaform)
[![Rust version](https://img.shields.io/crates/msrv/schemaform?style=flat-square)](https://crates.io/crates/schemaform)

**Build, edit and validate forms from trusted JSON Schema at runtime, without a UI framework.**

Part of [Schemaform](https://github.com/sagikazarmark/schemaform).
This synchronous core compiles a reusable Draft 2020-12 definition, tracks
edits separately from canonical JSON, and validates every accepted data change.
Use [`schemaform-dioxus`](https://crates.io/crates/schemaform-dioxus) to render it in Dioxus.

## Quick start

In a Rust binary project, add the dependencies for the `0.11` release line.
Use only [trusted data schemas](#trust-boundary). If your app also decodes
JSON with float fields, review the [build-wide effect on `serde_json`](#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build).

```bash
cargo add schemaform@0.11 serde_json@1
```

In `src/main.rs`, change a name and prepare a validated snapshot:

```rust
use schemaform::{FormDefinition, SubmissionOutcome, Transition};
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
        .expect("the generated name control should exist");

    let transition = form.user().input_text(name, "Grace")?;
    process_transition(&transition);

    let (transition, outcome) = form.prepare_submission().into_parts();
    process_transition(&transition);
    match outcome {
        SubmissionOutcome::Ready(snapshot) => {
            assert_eq!(snapshot.form_data(), &json!({ "name": "Grace" }));
            println!("{}", snapshot.form_data());
        }
        SubmissionOutcome::Blocked(blockers) => {
            eprintln!("blocked by {} finding(s)", blockers.iter().count());
        }
    }
    Ok(())
}

fn process_transition(transition: &Transition) {
    for identity in transition.changed() {
        eprintln!("form node changed: {identity:?}");
    }
    for identity in transition.removed() {
        eprintln!("form node removed: {identity:?}");
    }
}
```

Run `cargo run`. You'll see `{"name":"Grace"}` on standard output and
the changed node identities on standard error.

## Examples

Run these commands from the repository root. The tests execute the same
source files quoted here.

| Example | Run |
|---|---|
| [Edit and submit](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/quickstart.rs) | `cargo run -p schemaform --example quickstart` |
| [Seed defaults](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/seeded_defaults.rs) | `cargo run -p schemaform --example seeded_defaults` |
| [Select one or more options](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/finite_choices.rs) | `cargo run -p schemaform --example finite_choices` |
| [Supply protocol defaults](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/untyped_root.rs) | `cargo run -p schemaform --example untyped_root` |
| [Assert formats](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/format_assertion.rs) | `cargo run -p schemaform --example format_assertion` |
| [Save an incomplete draft](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/examples/advisory_submission.rs) | `cargo run -p schemaform --example advisory_submission` |

### Defaults

`create_form` leaves absent fields absent. Use `create_form_with_defaults`
or `FormBuilder::seed_defaults` to [seed leaf controls](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/forms.md#defaults) at creation.

<details>
<summary>Seed missing fields without overwriting existing values</summary>

```rust
use schemaform::FormDefinition;
use serde_json::json;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let definition = FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "properties": {
            "name": { "type": "string", "default": "Ada" },
            "quantity": { "type": "integer", "minimum": 1, "default": 1 },
            "shipping": {
                "type": "object",
                "additionalProperties": false,
                "properties": {
                    "country": { "type": "string", "default": "GB" }
                }
            }
        }
    }))?;

    // `create_form` leaves an absent member absent, whatever its `default` says.
    let form = definition.create_form(json!({ "quantity": 4 }))?;
    assert_eq!(form.form_data(), &json!({ "quantity": 4 }));

    // Seeding fills the absent scalars. The host's `quantity` wins, and the
    // absent `shipping` object is not invented although `country` has a default.
    let form = definition.create_form_with_defaults(json!({ "quantity": 4 }))?;
    assert_eq!(form.form_data(), &json!({ "name": "Ada", "quantity": 4 }));

    // The seeded data is the baseline: nothing is dirty until the user edits.
    let root = form.node(form.view().root()).expect("the root exists");
    for child in root.children() {
        let control = form.node(child).expect("a listed node exists");
        assert!(!control.is_dirty(), "a seeded control is not dirty");
    }

    // The same switch on the builder, for combining with limits or visibility.
    let form = definition.form(json!({})).seed_defaults().build()?;
    assert_eq!(form.form_data(), &json!({ "name": "Ada", "quantity": 1 }));

    println!("{}", form.form_data());
    Ok(())
}
```

</details>

### Finite choices

Use `enum`, `const` or annotated constant branches for a single choice. A
`uniqueItems: true` array over [finite options](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/forms.md#finite-choices) offers multiple selection.

<details>
<summary>Edit a scalar choice and toggle multiple options</summary>

```rust
use schemaform::{Form, FormDefinition, InstanceIdentity};
use serde_json::json;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let definition = FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "properties": {
            "priority": {
                "title": "Priority",
                "oneOf": [
                    { "const": "low", "title": "Low", "description": "When there is time." },
                    { "const": "high", "title": "High" }
                ]
            },
            "channels": {
                "title": "Channels",
                "type": "array",
                "uniqueItems": true,
                "items": {
                    "oneOf": [
                        { "const": "email", "title": "Email" },
                        { "const": "sms", "title": "SMS" },
                        { "const": "push", "title": "Push" }
                    ]
                }
            }
        }
    }))?;
    let mut form = definition.create_form(json!({ "priority": "low" }))?;

    // A constant choice is the scalar choice control `enum` produces: options
    // in authored order, labeled by their branch `title`, selected by value.
    let priority = control_at(&form, "/priority");
    let node = form.node(priority).expect("the priority control exists");
    assert!(node.definition().is_choice_selectable());
    assert_eq!(
        node.definition()
            .choice_options()
            .map(|option| (option.label(), option.description()))
            .collect::<Vec<_>>(),
        [("Low", Some("When there is time.")), ("High", None)]
    );
    assert_eq!(node.display_text().as_deref(), Some("Low"));
    form.user().set_value(priority, json!("high"))?;
    assert_eq!(form.form_data()["priority"], json!("high"));

    // A multiple choice stays an array node — items, identities, collection
    // operations — and additionally offers a toggle per option. It is a leaf
    // control, so the first toggle creates the absent array as typing into an
    // absent string creates the string. Members keep option order, not check
    // order; toggling a held value removes it.
    let channels = control_at(&form, "/channels");
    let node = form.node(channels).expect("the channels array exists");
    assert!(node.definition().is_multiple_choice());
    assert_eq!(
        node.definition()
            .choice_options()
            .map(|option| option.label())
            .collect::<Vec<_>>(),
        ["Email", "SMS", "Push"]
    );
    assert!(form.form_data().get("channels").is_none());
    form.user().toggle_choice(channels, json!("push"))?;
    assert_eq!(form.form_data()["channels"], json!(["push"]));
    form.user().toggle_choice(channels, json!("email"))?;
    assert_eq!(form.form_data()["channels"], json!(["email", "push"]));
    form.user().toggle_choice(channels, json!("push"))?;
    assert_eq!(form.form_data()["channels"], json!(["email"]));

    println!("{}", form.form_data());
    Ok(())
}

/// The form-tree node bound to `pointer`.
fn control_at(form: &Form, pointer: &str) -> InstanceIdentity {
    let mut pending = vec![form.view().root()];
    while let Some(identity) = pending.pop() {
        let node = form.node(identity).expect("a listed node exists");
        if node
            .binding()
            .is_some_and(|binding| binding.pointer().as_str() == pointer)
        {
            return identity;
        }
        pending.extend(node.children());
    }
    panic!("no control is bound to {pointer}")
}
```

</details>

### Protocol-profile schemas

If a protocol implies a dialect and an object root, [supply those defaults](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/validation.md#protocol-profile-schemas)
before compilation. The compiler does not infer them.

<details>
<summary>Supply a missing dialect and root type for a known protocol</summary>

```rust
use schemaform::{CompileError, Dialect, FormDefinition};
use serde_json::{Value, json};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    // An elicitation schema as it can arrive on the wire: no `$schema`, and the
    // protocol defaults the root `type` to `object`, so the sender may leave it
    // out.
    let mut data_schema = json!({
        "properties": {
            "name": { "type": "string" }
        },
        "required": ["name"]
    });

    // The protocol fixes the dialect, so the host supplies it. Under plain JSON
    // Schema an untyped root still accepts any instance, and the compiler
    // refuses to guess a form for it.
    let compile = |data_schema: Value| {
        FormDefinition::compiler(data_schema)
            .default_dialect(Dialect::Draft202012)
            .compile()
    };
    let Err(CompileError::Capability(report)) = compile(data_schema.clone()) else {
        panic!("an untyped root has no single representation");
    };
    assert!(
        report
            .findings()
            .any(|finding| finding.code() == "validation.type.unconstrained")
    );

    // The host applies the protocol's default root type before compiling.
    if let Value::Object(root) = &mut data_schema {
        root.entry("type").or_insert_with(|| json!("object"));
    }
    let definition = compile(data_schema)?;
    let form = definition.create_form(json!({ "name": "Ada" }))?;

    println!("{}", form.form_data());
    Ok(())
}
```

</details>

### `format` is an annotation unless asserted

Use `FormCompiler::assert_formats` to [enforce specific formats](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/validation.md#assert-string-formats).
The [browser widget](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform-dioxus/README.md#string-formats-and-browser-widgets) alone never makes a format mandatory.

<details>
<summary>Compare default validation with explicit email and date-time checks</summary>

```rust
use schemaform::{AssertedFormat, FormDefinition, SubmissionOutcome, form::SubmissionBlocker};
use serde_json::json;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let data_schema = json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "properties": {
            "when": { "type": "string", "format": "date-time" },
            "email": { "type": "string", "format": "email" },
            "id": { "type": "string", "format": "uuid" }
        }
    });
    // A date-time with no zone offset, as a `datetime-local` widget writes it.
    let form_data = json!({ "when": "2025-01-31T09:30", "email": "ada", "id": "x" });

    // By default `format` is an annotation: nothing here is a finding.
    let mut form = FormDefinition::compile(data_schema.clone())?.create_form(form_data.clone())?;
    let (_, outcome) = form.prepare_submission().into_parts();
    assert!(matches!(outcome, SubmissionOutcome::Ready(_)));

    // Asserting `date-time` and `email` makes both values findings; `uuid`,
    // which is not asserted, stays an annotation.
    let definition = FormDefinition::compiler(data_schema)
        .assert_formats([AssertedFormat::DateTime, AssertedFormat::Email])
        .compile()?;
    let mut form = definition.create_form(form_data)?;
    let (_, outcome) = form.prepare_submission().into_parts();
    let SubmissionOutcome::Blocked(blockers) = outcome else {
        panic!("values that do not match an asserted format block submission");
    };
    let mut failing = blockers
        .iter()
        .filter_map(|blocker| match blocker {
            SubmissionBlocker::Validation(finding) if finding.code() == "format" => {
                Some(finding.instance_location().as_str().to_owned())
            }
            _ => None,
        })
        .collect::<Vec<_>>();
    failing.sort();
    assert_eq!(failing, ["/email", "/when"]);

    println!("{failing:?}");
    Ok(())
}
```

</details>

### Two submission paths

`prepare_submission` returns all blockers or one validated snapshot.
Use [advisory submission](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/validation.md#two-submission-paths)
when your application needs the data even if it is invalid.

<details>
<summary>Save a draft with validation and parse findings</summary>

```rust
use schemaform::{FormDefinition, form::SubmissionBlocker};
use serde_json::json;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let definition = FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "additionalProperties": false,
        "properties": {
            "quantity": { "type": "integer", "minimum": 1 }
        }
    }))?;
    let mut form = definition.create_form(json!({ "quantity": 0 }))?;
    let quantity = form
        .node(form.view().root())
        .and_then(|root| root.children().next())
        .expect("the generated quantity control should exist");

    // Out of range: the gated path would refuse. The advisory path hands over
    // the data as it stands, with the `minimum` finding beside it.
    let (transition, advisory) = form.prepare_advisory_submission().into_parts();
    assert!(
        !transition.is_empty(),
        "preparation marks submission attempted"
    );
    assert_eq!(advisory.form_data(), &json!({ "quantity": 0 }));
    assert_eq!(
        advisory.findings().map(describe).collect::<Vec<_>>(),
        ["minimum at /quantity"]
    );

    // Unparseable: the edit buffer never becomes form data. The member keeps
    // its prior canonical value, and a parse finding joins the validation one.
    form.user().input_text(quantity, "-")?;
    let (_, advisory) = form.prepare_advisory_submission().into_parts();
    assert_eq!(advisory.form_data(), &json!({ "quantity": 0 }));
    assert_eq!(
        advisory.findings().map(describe).collect::<Vec<_>>(),
        ["parse InvalidInteger", "minimum at /quantity"]
    );

    println!("{}", advisory.form_data());
    Ok(())
}

fn describe(blocker: &SubmissionBlocker) -> String {
    match blocker {
        SubmissionBlocker::Parse { kind, .. } => format!("parse {kind:?}"),
        SubmissionBlocker::Validation(finding) => {
            format!(
                "{} at {}",
                finding.code(),
                finding.instance_location().as_str()
            )
        }
        other => format!("{other:?}"),
    }
}
```

</details>

## Documentation

- [Parse input, resolve references and validate changes](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/validation.md)
- [Manage presence, defaults and choices](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/forms.md)
- [Browse the `0.11.0` API](https://docs.rs/schemaform/0.11.0/schemaform/)

## Compatibility

Use a non-null fixed-object root with scalars, nested fixed objects and
at most one homogeneous array per root-to-leaf branch. Scalar controls and
fixed-object properties may accept null. Nullable arrays and nullable object
items block compilation. See the [capability boundary](https://github.com/sagikazarmark/schemaform#capability-boundary)
for strict compilation and lenient analysis.

### Feature flags

The crate has no public Cargo features. Product behavior is unconditional;
repository qualification hooks are not Cargo features and cannot be enabled by
dependency feature unification or `--all-features`.

### `serde_json/arbitrary_precision` is enabled for the whole build

`schemaform` depends on `serde_json/arbitrary_precision` and on
`jsonschema/arbitrary-precision`, which enables the same `serde_json` feature.
Cargo unifies features per crate across a build, so every `serde_json` user in a
host that depends on `schemaform` gets `arbitrary_precision` — including the
code that parses the host's own wire protocol and never asked for it. There is
no feature to turn this off, and this is not an oversight: exact numbers are the
product's number model, not an option layered on top of it. Under stock
`serde_json`, `0.1000000000000000000000000000000000000001` becomes `0.1` and
`184467440737095516160` becomes `1.8446744073709552e20` before the engine ever
sees them. Everything the engine promises about numbers rests on the literal
surviving:

- Form data keeps the spelling the user typed or the host supplied, and
  `display_text` renders it back; a form library that silently rewrites what the
  user typed is not a lighter mode of this one.
- Dirty state, edit no-op detection, choice matching, and host transactions
  compare numbers by mathematical value, so `1e3`, `1000`, and `1000.0` are one
  value with three spellings.
- Integer edits accept up to 4096 canonical digits by default, and
  `minItems`/`maxItems` bounds beyond `u64` are enforced exactly.
- The validator compares `minimum`, `maximum`, `multipleOf`, `const`, and `enum`
  against the authored literal, and bound findings report that literal rather
  than a rounding of it.

#### What changes for the host's own decoding

With `arbitrary_precision`, `serde_json` hands a number to a type that asks for
"any value" as a `u64` or `i64` when the literal is an integer that fits, and
otherwise — a fraction, an exponent, or an integer beyond `u64` or below `i64`
— as a one-entry map carrying the literal. A plain struct field typed `f64` is
unaffected: it asks for a float and gets one. The first failure shape is loud.
Anything that buffers before deciding what it is — `#[serde(tag = "…")]`,
`#[serde(untagged)]`, `#[serde(flatten)]`, or any other path through `serde`'s
content buffer — receives the map and fails with
`invalid type: map, expected f64` or
`data did not match any variant of untagged enum …`. Integer-only fields in
those same types keep working, which is why the failure is easy to miss.

The second shape is silent. A wrapper that decodes an optional field on a
best-effort basis — `serde_with`'s `DefaultOnError`, a
`#[serde(default, deserialize_with = …)]` pair that swallows the inner error,
or a protocol crate's own equivalent — has to buffer the value before it can
fall back, so it takes the same path: the typed decode receives the map and
fails, and the wrapper substitutes the default. The enclosing message decodes
successfully with the field absent, and no error reaches the host.
`{"cost":{"amount":0.10,"currency":"USD"}}` becomes a message with no cost and
`{"annotations":{"priority":0.50}}` becomes annotations with no priority.
Integer literals behind the same wrapper keep their value, so both shapes are
easy to miss for the same reason.

Decoding through `serde_json::Value` first is only a partial escape. `Value`
emits a float for a stored literal only when its spelling is what `f64`
formatting would produce: `0.5` and `1.0` come through; `1.50`, `1e2`, and
`2.5E0` still fail, or are still dropped.

#### Add a tripwire; if it fires, canonicalize

Put a test on your wire layer that decodes a representative message through the
real decode path and asserts the presence and value of a float field that sits
behind a default-on-error wrapper. `is_ok()` is not enough: a dropped field
leaves the decode successful, so a tripwire that only checks that decoding
succeeded passes under the feature. Use spellings `f64` formatting would not
reproduce — they fail on the direct path and through `Value` alike — so the test
fires however the wire layer decodes today and however the field is guarded,
and it points at the wire layer rather than at the form:

```rust
#[test]
fn wire_messages_keep_their_float_fields_under_the_current_dependency_set() {
    // Fires when any dependency enables `serde_json/arbitrary_precision`. The
    // `expect` catches a buffered float field that fails outright; the
    // `assert_eq!` catches a default-on-error field that decodes to its
    // default, which `is_ok()` alone would miss.
    let message = r#"{"cost":{"amount":0.10,"currency":"USD"}}"#;
    let usage = wire::decode::<Usage>(message)
        .expect("the wire layer should decode non-canonical numbers");
    assert_eq!(
        usage.cost.map(|cost| cost.amount),
        Some(0.1),
        "the wire layer should keep a default-on-error float field"
    );
}
```

If the wire types are yours, `serde_json::Number` fields decode under either
configuration. If they are not, re-spell the numbers to what stock `serde_json`
would have produced before the typed decoder sees them. At the cost of parsing
twice, this restores stock behavior for every message stock `serde_json` would
have accepted, including integers beyond `u64` becoming floats:

```rust
use serde::de::DeserializeOwned;
use serde_json::{Number, Value};

/// Decodes a wire message the way stock `serde_json` would have.
pub fn decode_wire<T: DeserializeOwned>(text: &str) -> serde_json::Result<T> {
    let mut value: Value = serde_json::from_str(text)?;
    canonicalize_numbers(&mut value);
    serde_json::from_value(value)
}

/// Re-spells every number that is not a machine integer as the `f64` it rounds to.
fn canonicalize_numbers(value: &mut Value) {
    match value {
        Value::Number(number) if !number.is_u64() && !number.is_i64() => {
            if let Some(float) = number.as_f64().and_then(Number::from_f64) {
                *number = float;
            }
        }
        Value::Array(items) => items.iter_mut().for_each(canonicalize_numbers),
        Value::Object(members) => members.values_mut().for_each(canonicalize_numbers),
        _ => {}
    }
}
```

Canonicalize only what the host decodes for itself. When a message carries a
data schema or form data bound for `schemaform` — as a protocol that ships the
form's schema inside its own envelope does — take that subtree from the
`Value` before the pass and hand it over unchanged; a typed `f64` field could
not have carried the exact literal anyway, and the engine's exactness depends on
receiving it. Because the pass runs before any wrapper sees the value, it
restores a default-on-error field as well: `0.10` reaches the wrapper as `0.1`
and decodes to `Some(0.1)`. The repository's own qualification tests hold this
section to the locked `serde_json`: they assert that the direct path fails, that
a default-on-error field is dropped, that the `Value` detour is partial, and
that the recipe above — compiled from the same file the block is checked against
— decodes every spelling listed here and restores the dropped field.

## Outcomes and errors

Structurally permitted but invalid data can still be edited. A blocked
submission is an outcome, not an operation error. See the
[error table](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/validation.md#outcomes-and-errors)
for the result type at each stage.

## Read-only forms

`Form::set_read_only(true)` disables user operations while preserving host
access. See [read-only behavior](https://github.com/sagikazarmark/schemaform/blob/main/crates/schemaform/docs/forms.md#read-only-forms)
for how this interacts with `readOnly` annotations.

## Security considerations

### Trust boundary

Data schemas must be application-trusted for evaluator work. The package
meta-validates schemas, denies implicit I/O, and applies finite structural
limits, but it does not provide CPU, deadline, regex-work, or total evaluation
fuel containment for hostile schemas. Form data, UI schemas, edit buffers,
findings, and library-owned state growth are structurally bounded.

`writeOnly` affects built-in presentation. It does not hide data from host code,
validation, submission snapshots, or custom adapters. Applications remain
responsible for secrets, persistence, transport, and authorization.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
