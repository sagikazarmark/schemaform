# schemaform

[![crates.io](https://img.shields.io/crates/v/schemaform?style=flat-square)](https://crates.io/crates/schemaform)
[![docs.rs](https://img.shields.io/docsrs/schemaform?style=flat-square)](https://docs.rs/schemaform)

**Runtime JSON Schema form definitions, state, validation, and submission.**

`schemaform` is a synchronous, Dioxus-free form engine for form shapes
discovered at runtime from application-trusted JSON Schema Draft 2020-12 data
schemas. It compiles a reusable definition, owns canonical JSON form data and
edit state, validates every accepted data change, and prepares immutable
submission snapshots, or advisory submissions for hosts that decide validity
themselves.

The first release supports a non-null fixed-object root containing supported
scalars, nested fixed objects, and one homogeneous array per root-to-leaf
branch. Scalar controls and fixed-object properties may accept null. Nullable
arrays and nullable object items are capability-blocking. Unsupported editing
semantics are reported explicitly rather than guessed or silently omitted.

Finite scalar choices come from `enum`, `const`, or a constant choice — a
`oneOf` or `anyOf` of annotated constants — and a `uniqueItems` array over a
finite choice is a multiple choice; [Finite Choices](#finite-choices) records
both.

Use [`schemaform-dioxus`](../schemaform-dioxus/README.md) to render a compiled
definition in a Dioxus browser application.

## Install

```toml
[dependencies]
schemaform = "0.10"
```

## Quick Start

The examples in this README are files under [`examples/`](examples/), quoted
verbatim and run by the crate's tests, so what they assert holds against the
current API. `cargo run -p schemaform --example <name>` runs one.

`examples/quickstart.rs` compiles a trusted data schema, creates a form, edits
a control, and prepares a gated submission
(`cargo run -p schemaform --example quickstart`):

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

For inputs received as bytes, use `json::parse_data_schema`,
`json::parse_form_data`, and `json::parse_ui_schema_v1` before compilation or
construction. APIs accepting an existing `serde_json::Value` still enforce
post-parse structural limits, but cannot retroactively bound parsing or prior
allocation.

Strict UI-schema wire failures retain both the exact JSON Pointer and an owned
human-readable reason in `JsonParseError::InvalidUiSchema`. The reason is a
diagnostic rather than a stable machine-readable category; compiler-owned
UI-schema failures use `definition::UiSchemaInputErrorKind` where a stable
category is required.

Use `FormDefinition::compiler` when supplying a complete in-memory resource
graph, an authored UI schema, a default dialect for known inputs, or custom
finite limits. Resource retrieval is denied; referenced resources must be
provided by the application.

Open fixed objects compile strictly. Omitting `additionalProperties` or setting
it to `true` produces an `Info`-severity capability finding,
`applicator.additional-properties.open`: declared properties are editable, and
undeclared members are preserved and validated through edits, reset, and
submission. Hosts can inspect the finding through `capability_findings()`; the
default Dioxus presentation omits informational capability findings.
Schema-valued additional properties and pattern properties still produce
warnings when the editable projection is fixed, and unsupported dynamic-key
editing remains blocking. Adding `additionalProperties: false` changes which
form data is valid; use it only when undeclared members should be rejected.

## Outcomes And Errors

| Stage | Public result |
| --- | --- |
| Bounded JSON ingestion | `JsonParseError` |
| Data-schema and UI-schema compilation | `CompileError` |
| Form construction | `FormBuildError` |
| User operations | `form::UserOperationError` |
| Privileged host transactions | `form::TransactionError` and `form::HostCommitError` |
| Reinitialization and external findings | Dedicated typed errors in `form` |
| Gated submission | `SubmissionOutcome::Ready` or `SubmissionOutcome::Blocked` |
| Advisory submission | `AdvisorySubmission` with its findings |

Schema-invalid but structurally permitted form data remains constructible,
visible, and repairable. A blocked submission is an ordinary outcome, not an
operation error. `prepare_submission` finalizes parseable buffers, updates
finding visibility, validates, and returns all current blockers or one immutable
snapshot. Serialization and transport remain application responsibilities.
Validation findings expose stable keyword codes, instance and data-schema
locations, and code-specific structured parameters through `ValidationFinding`;
adapters and hosts own localized presentation text.

For a live preview, `form.view().validation_outcome()` reports schema validity
and `form.view().blocking_findings()` includes parse, validation, capability
and external blockers even when hidden. Neither read finalizes edit buffers
or marks submission attempted.

## Two Submission Paths

The form is the authority on validity only when the host wants it to be.

| | `prepare_submission` | `prepare_advisory_submission` |
| --- | --- | --- |
| Returns | `SubmissionOutcome::Ready(SubmissionSnapshot)` or `SubmissionOutcome::Blocked(SubmissionBlockers)` | `AdvisorySubmission`: form data plus every finding the gated path would have blocked on |
| Refuses on | Parse blockers, validation findings, indeterminate validation, blocking capability findings, blocking external findings | Nothing; the same findings are reported as advisories |
| Data when findings exist | None | The current form data, which may violate the data schema |
| Unparseable edit buffers | Block | Stay out of the data and are reported as parse findings |
| Wants it | A host that treats the form as the last word: the snapshot is valid by construction and safe to send | A host that decides validity itself: a draft that may be saved incomplete, a client whose server validates again, or a protocol probe that must send what the data schema forbids to observe the other side |

Both paths prepare identically: they mark submission attempted, finalize
parseable edit buffers, and return a `Transition` the caller must process
because submission-only findings may have become visible. An
`AdvisorySubmission` is a different type from `SubmissionSnapshot` and offers
no conversion into one, so consumers expecting validated data cannot receive
findings-laden data by accident. The engine never commits unparseable numeric
text as a string; what to send for a member that could not be parsed is the
host's decision about its own wire format.

`examples/advisory_submission.rs` walks the second column: an out-of-range
value, then an unparseable edit buffer, each handed over with its findings
(`cargo run -p schemaform --example advisory_submission`):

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

## Defaults

JSON Schema gives `default` no semantics: it is an annotation, and a form
library that fills form data from it has made a policy decision on the host's
behalf. So the library's own position is never to seed defaults on its own.
`create_form` and the `FormBuilder` leave an absent member absent whatever its
data schema says; the `default` reaches presentation as
`DataSchemaAnnotations::defaults` and shapes a control's `creation_seed`, and
the user or the host puts a value there explicitly. Two rules govern absence.
An absent optional container is materialized by an explicit presence operation,
never because it had a default: a keystroke in a control nested inside an
absent object would have to conjure its parents, and which parent is meant is
ambiguous. An absent leaf control is created by its first edit: typing into an
absent scalar creates the value. A multiple choice is a leaf control though its
data is an array, so its first toggle creates the array (see
[Finite Choices](#finite-choices)).

For a fixed-object property with `"type": ["object", "null"]`, `set_null`
writes JSON null, `materialize` turns absence or null into the object creation
seed (a unique object default or `{}`), and `remove_value` removes the member
when optional. Requiredness rules out removal, not null. Descendant edits
require an existing object; setting it to null discards their buffers and
retires any nested array items.

The other policy — most form libraries seed defaults, and several protocols say
a client SHOULD — is one call away rather than a walk over the definition tree
by hand. `examples/seeded_defaults.rs` creates the same form under both
policies (`cargo run -p schemaform --example seeded_defaults`):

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

`create_form_with_defaults` (and `FormBuilder::seed_defaults`) seeds at
creation, and the seeded data is the baseline: seeded controls are neither
touched nor dirty, `reset` restores the seeded data, and the revisions start
where an equivalently seeded `create_form` would. The rules are:

- Every absent leaf control — scalar, choice, or multiple choice — inside an
  object the data already holds is seeded from its property-level `default`.
  A multiple choice with `"default": ["a"]` starts as `["a"]`, just as a string
  with `"default": "Ada"` starts as `"Ada"`.
- Containers are outside this policy: an absent optional object — `shipping`
  above — or plain homogeneous array stays absent even with its own `default`.
  Whether property-level defaults should also seed optional objects and
  homogeneous arrays of rows is an open, separate decision. An array's
  item-level defaults apply only within items the data already holds, never
  inventing items that do not exist.
- Host-supplied data wins. A member present in the form data the host
  supplies is never overwritten, including a present `null` or `[]`.
- A `default` that does not satisfy its own data schema is seeded anyway and
  reported as a finding, exactly as if the user had typed it. A `null` default
  on a nullable scalar is seeded as `null`. The core does not second-guess an
  authored default; it says so. Multiple-choice defaults with non-option
  members, duplicates, or too many items are likewise seeded and reported.
- A leaf control whose applicable data schemas declare two different defaults has
  no single authored default and is left absent.
- Seeding follows the data schema, not the UI schema: a control an authored
  layout omits is still seeded, because `default` describes the data.

## Finite Choices

Finite scalar choices come from `enum`, `const`, or a constant choice: a `oneOf`
or `anyOf` whose every branch is one scalar `const` plus annotations (`title`,
`description`, `$comment`, `deprecated`, `examples`, and keywords outside the
Draft 2020-12 vocabularies), optionally with a `type` the constant satisfies. A
constant choice compiles to the same choice control as `enum` with each option
labeled by its branch `title`, carrying its branch `description`, in authored
branch order; `enum` options stay sorted by value as before. Every other `oneOf`
or `anyOf` — a branch with any further assertion, applicator or annotation such
as `default`, a boolean-schema branch, or a `oneOf` with duplicate constants —
remains capability-blocking, and the finding names the reason.

An array that asserts `uniqueItems: true` over a finite item choice (`enum`, or
a constant choice) is a multiple choice: distinct members drawn from a finite
set. It still compiles to a homogeneous array — same node, item identities,
bindings, findings and collection operations — and additionally reports
`DefinitionNodeView::is_multiple_choice` with the item options as the array
node's `choice_options`, so a presentation can offer one toggle per option.
`UserActions::toggle_choice` adds a member in option order (checking B then A
yields `[A, B]`) or removes every item carrying it, without being gated by
`minItems` or `maxItems`, which remain findings. The control creates its array
on the first toggle: a multiple choice is a leaf control, its array-ness a
storage detail, so checking an option on an absent array yields `[value]` as
typing into an absent string yields the string — one data transition, dirty,
not yet touched. Unchecking the last member leaves `[]`, a value the user chose
and distinct from absent; `remove_value` reaches absence as for any optional
leaf, and `materialize` stays offered while absent for a host that wants the
explicit step. A member the data holds that is
no option is incompatible data offered for replacement, not dropped or invented
as an option. Because a multiple choice presents no item of its own, the array
node also attaches findings located at its items and can be blurred like a
scalar control, so its findings follow its own interaction state. Without
`uniqueItems`, or without a finite item choice, the array is a list of rows as
before.

`examples/finite_choices.rs` reads both kinds of option back and edits each by
value (`cargo run -p schemaform --example finite_choices`):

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

## Protocol-Profile Schemas

Some protocols restrict JSON Schema to a flat object and fill in what the
sender leaves out. ACP elicitation schemas are like this: ACP defaults the root
`type` to `object`, and protocol schemas rarely carry `$schema`. Under plain JSON
Schema an untyped root accepts any instance, so the compiler reports
`validation.type.unconstrained` rather than guessing that the form is an
object. A schema with no `$schema` fails qualification with `MissingDialect`.

The library applies plain JSON Schema semantics and leaves a protocol's defaults
to the host, which already knows which protocol it speaks. Apply them before
compiling: set `FormCompiler::default_dialect`, and insert the root
`"type": "object"` when it is absent. Validation then runs against the schema
the protocol meant. `examples/untyped_root.rs` shows both
(`cargo run -p schemaform --example untyped_root`):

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

## Read-Only Forms

A host can make a whole form read-only — to keep an answered form on screen,
say — with `Form::set_read_only(true)`, or create it that way with
`FormBuilder::read_only`. Every node then reports `NodeView::is_read_only` and
no allowed operations, and `UserActions` refuses every edit, presence and
collection operation, and blur with `UserOperationError::OperationNotAllowed`.
It is runtime state, not a data-schema annotation: host operations —
transactions, reinitialization, external findings, and submission preparation —
keep working, form data and findings are untouched, and
`Form::set_read_only(false)` restores what the schema's own `readOnly`
annotations allow. Changing it advances only the state revision and reports the
nodes whose view changed.

## Trust Boundary

Data schemas must be application-trusted for evaluator work. The package
meta-validates schemas, denies implicit I/O, and applies finite structural
limits, but it does not provide CPU, deadline, regex-work, or total evaluation
fuel containment for hostile schemas. Form data, UI schemas, edit buffers,
findings, and library-owned state growth are structurally bounded.

`writeOnly` affects built-in presentation. It does not hide data from host code,
validation, submission snapshots, or custom adapters. Applications remain
responsible for secrets, persistence, transport, and authorization.

### `format` is an annotation unless asserted

By default `format` is collected as an annotation and never asserted, as Draft
2020-12's default vocabulary has it: a string that does not look like its
`format` is valid, and no finding is raised for it. The annotation reaches
adapters through `DataSchemaAnnotations::formats`. The Dioxus adapter's built-in
string control uses it to pick the browser widget — `email`, `url`, `date` — and
takes `date-time` and `time` as RFC 3339 text, since no browser widget writes a
zone offset; its README records the
[mapping, the host override, and why `date-time` has no picker](../schemaform-dioxus/README.md#string-formats-and-browser-widgets).
That is presentation only: the data stays the string the user entered.

A host that wants formats checked asserts them when it compiles.
`examples/format_assertion.rs` compiles one data schema both ways
(`cargo run -p schemaform --example format_assertion`):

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

A value that does not match an asserted format is invalid, with an ordinary
validation finding at that value — code `format`, parameter `format` — so finding
visibility, gated blocking, and advisory submission treat it like any other.
Every format not asserted stays an annotation. The asserted set is part of the
definition fingerprint.

The assertion is an explicit allow-list of `AssertedFormat` values rather than a
switch for every format the validator knows, so a host opts into exactly the
checks it means. Every check offered is linear in the value. `regex` is
deliberately not offered: checking it compiles the value as a regular expression,
which is work the evaluation story does not bound. `idn-email` and
`idn-hostname` are not built into this release.

## Feature Flags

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

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](../../LICENSE-APACHE) or <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](../../LICENSE-MIT) or <http://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
