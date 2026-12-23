# schemaform-dioxus

[![crates.io](https://img.shields.io/crates/v/schemaform-dioxus?style=flat-square)](https://crates.io/crates/schemaform-dioxus)
[![docs.rs](https://img.shields.io/docsrs/schemaform-dioxus?style=flat-square)](https://docs.rs/schemaform-dioxus)

**Client-side [Dioxus](https://dioxuslabs.com) adapter for runtime JSON Schema
forms.**

`schemaform-dioxus` renders a [`schemaform`](../schemaform/README.md)
`FormDefinition` as accessible, unstyled semantic HTML in a client-side-rendered
Dioxus application: a browser, or a desktop or mobile WebView. It keeps Dioxus
state out of the core engine and provides explicit control renderer, structure
renderer, finding presenter, localization, and extension seams.

## Install

Both crates are published on crates.io and share one version. Add the same
version of each:

```toml
[dependencies]
schemaform = "0.10"
schemaform-dioxus = "0.10"
```

See the [GitHub releases](https://github.com/sagikazarmark/schemaform/releases)
for what changed in each release.

## Quick Start

```rust,no_run
use dioxus::prelude::*;
use schemaform::FormDefinition;
use schemaform_dioxus::{SchemaForm, RenderConfiguration, use_form};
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
# fn main() {}
```

`use_form` constructs one browser-local `FormHandle`. It never seeds defaults:
absent optional members stay absent until the user or the host puts something
there. `use_form_with_defaults` is the same hook over the core's
`create_form_with_defaults`, for a host that wants every absent leaf control
(scalar, choice, or multiple choice) seeded from its property-level data-schema
`default` at creation; the seeded data is the baseline, so
those controls start neither touched nor dirty and `reset` restores them. The
core README's [Defaults](../schemaform/README.md#defaults) section records what
is and is not seeded and why the library never seeds on its own.
`RenderConfiguration::bind` performs definition-stable renderer and extension
preflight before mounting. `SchemaForm` calls `on_submit` only for a ready
snapshot; blocked submission updates finding presentation and focus instead.
That is the default, gated `SubmissionMode`; a host that decides validity itself
sets `submission_mode: SubmissionMode::Advisory` and receives every submission
through `on_advisory_submit` instead (see
[Submission](#errors-and-platform-boundary) below).
Adapter operation failures are reported through the optional `on_error`
callback and are dropped when it is not set.

Handle operations are fallible because host callbacks can re-enter a handle.
Borrow conflicts return `HandleError::BorrowConflict` or
`HandleTransactionError` rather than panicking. Core transaction closure and
commit failures remain available through the transaction error variant. A
handle retained after the Dioxus scope that created it is unmounted returns
`HandleError::Disposed` before reading or mutating core state; render preflight
reports the corresponding `BindFinding::Disposed`.

## Live previews

`form.reader().snapshot()` subscribes to form transitions and returns one owned
`FormSnapshot`. It includes `data_revision`, `state_revision`, canonical
`form_data`, `blocked_edits`, the core `validation_outcome`, and
`has_blocking_findings`. The flag includes hidden validation and external
findings, parse blockers, indeterminate validation and blocking capability
findings. Reading leaves submission state, edit buffers and visibility alone.

```rust
# use dioxus::prelude::*;
# fn preview(form: schemaform_dioxus::FormHandle) {
let reader = form.reader();
let preview = use_memo(move || reader.snapshot());
if let Ok(state) = preview() && !state.has_blocking_findings {
    println!("{}", state.form_data);
}
# }
```

For example, typing `5.` into a number keeps `5` in the JSON. Its `BlockedEdit`
holds the exact `text`, parse `kind`, stable `target` and current `binding`,
which follows an array item when moved. Use `reader.read()` for visible
findings without cloning the JSON, or `reader.form_data()` for a nonreactive copy.

## Customization And Localization

Finding summaries identify a bound target as `Label (/current/pointer): message`.
The label and finding message are localized first, then the summary wrapper uses
`schemaform.finding.summary-entry` with `label`, `path`, and `message` parameters.
The current pointer disambiguates repeated item labels and follows array moves;
node-local finding text stays short. All finding presenters, including registry
renderers, receive the prepared summary text through `FindingDescriptor::text`.
Missing-required findings target the missing property's control where one exists,
while their validation instance and keyword locations still describe the parent
object's `required` assertion. Findings with no projected property control retain
the parent/root target.

A custom `ControlRenderer` owns the entire control region: label, widget, help
text, and local findings. The adapter renders exactly what the renderer
returns and contributes nothing after it. The `ControlRenderContext` hands the
renderer everything it needs, pre-localized:

- `presentation()` is the node presentation: the `element_id` the primary
  element must carry, the localized `label` and whether it is `label_visible`,
  optional `help` with the element id it must carry, local `findings` as
  descriptors with stable ids, `invalid`, `presence`: the presence affordances
  the core allows right now, and `incompatible_value`: the serialized current
  value while the node cannot edit it but the core allows replacement, as the
  built-in shows beside its replace button. `described_by()` joins the help and
  finding ids for `aria-describedby`; `present_help()` renders the help as the
  built-in does; `present_findings()` renders the findings through the
  configured local finding presenter so presenter swaps keep working without
  re-calling the renderer.
- Each `Affordance` in `presence` is a pre-localized, pre-authorized action:
  its `kind` (`Set`, `SetNull`, `RemoveValue`, `Replace` on a scalar control;
  `Materialize`, `Replace`, `RemoveValue` on a multiple choice, which is an
  array node; `AffordanceKind` is non-exhaustive and also carries the container
  and collection kinds handed to structure renderers), localized `label`, the
  `id` the triggering element must carry, an optional `accessible_name` to use
  as `aria-label` when it is `Some`, and an `invoke()` method that performs the
  core operation and reports failures to `on_error` itself. The list holds
  exactly the operations the built-in would offer: set only while the value is
  missing or null and a creation seed exists, replace only while the core
  allows replacement and a seed exists, set null and remove value whenever the
  core allows them. Renderers place affordances; they do not reconstruct the
  rules.
- `control()` is the control facets: `kind` (`String`, `Number`, `Integer`,
  `Boolean`, `Choice`, `Constant`, `MultipleChoice`), the control binding as
  `name`, `required`, `multiple_choice_required_notice` (localized field-presence wording),
  `disabled`, `read_only`, `write_only`, `touched`, `dirty`, `nullable`, the
  localized write-only replacement label and placeholder, write-only status
  text, and boolean value labels the built-in uses, `format`: the data
  schema's `format` annotation as authored, `None` when there is none or the
  applicable subschemas name different ones, and `input_type` and
  `placeholder`: the `<input>` type and localized placeholder the built-in
  renders for it, with the host's overrides applied (see
  [String formats and browser widgets](#string-formats-and-browser-widgets)).
- `node()` is a target-scoped reactive reader, `actions()` the approved scalar
  actions for that node, and `extensions()` the prepared extension decorators.
- `report(result)` routes a failed `actions()` call to `SchemaForm::on_error`
  and returns the success value as `Option`, so a renderer never has to drop a
  `HandleError` such as a borrow conflict or a rejected write.

Every id referenced by the presentation names an element the renderer is
responsible for emitting; finding-summary focus and label association rely on
the primary element carrying `element_id`. The context is `PartialEq`, so it
can be passed as a prop to a child component.

Custom renderers do not receive the complete form handle or unrestricted core
mutation authority. Collection actions are obtainable through the node reader,
and the core rejects them for nodes that are not arrays. Custom renderers,
presenters, localizers, and extension handlers are trusted host code and may
capture authority independently.

Homogeneous array composition remains adapter-owned: item identity, keying,
focus after a mutation, and live-region announcements are never delegated. The
array's *chrome* is replaced through the `CollectionRenderer` structure slot
described below, not through a widget. Array-level exact widget requests are
preserved by stable UI-schema v1 parsing and compilation but fail render
binding with `BindFinding::UnsupportedCollectionWidget`, even if registered.
Matchers are not evaluated for array nodes. Inline item templates are still
preflighted in full, and eligible controls within them retain exact or
matcher-selected custom renderers and prepared extensions. The one exception is
an array the core reports as a multiple choice (`uniqueItems: true` over a
finite item choice): it is a control of kind `MultipleChoice`, so exact widgets
and matchers apply to it and the collection renderer is never consulted (see
[Headless edit hooks](#headless-edit-hooks)).

`ControlRenderContext` does not expose raw data schemas. Control-specific
authored configuration may be interpreted by an extension handler while it
prepares its decorator, but is not exposed as an open-ended renderer-options
object.

An exact-widget renderer renders its whole region from the node-scoped context,
places the presence affordances the adapter computed, and reports operation
failures. Render-time reads are the one place a renderer legitimately falls back
instead of reporting: a node that cannot be read is about to be unmounted, so
the renderer renders nothing rather than raising an error on every frame. The
example below wires `oninput` directly to `actions().input_text`; a text
control that should behave exactly like the built-in, including IME
composition, uses `use_text_edit` from the [Headless edit hooks](#headless-edit-hooks)
section instead.

```rust
use std::sync::Arc;
use dioxus::prelude::{Element, rsx};
use schemaform::WidgetSymbol;
use schemaform_dioxus::{
    ControlRegistry, ControlRenderContext, ControlRenderer,
};

struct TextRenderer;

impl ControlRenderer for TextRenderer {
    fn render(&self, context: ControlRenderContext) -> Element {
        // A node that cannot be read right now is unavailable; render nothing for it.
        let Some(projection) = context.node().read().ok().flatten() else {
            return rsx! {};
        };
        let actions = context.actions().clone();
        let reporter = context.clone();
        let presentation = context.presentation();
        let control = context.control();
        let presence = presentation.presence.clone();
        rsx! {
            label { r#for: presentation.element_id.clone(), "{presentation.label}" }
            input {
                id: presentation.element_id.clone(),
                name: control.name.clone(),
                value: projection.value.unwrap_or_default(),
                required: control.required,
                disabled: control.disabled,
                readonly: control.read_only,
                "aria-invalid": presentation.invalid,
                "aria-describedby": presentation.described_by(),
                oninput: move |event| {
                    reporter.report(actions.input_text(event.value()));
                }
            }
            if let Some(help) = &presentation.help {
                p { id: help.id.clone(), "{help.text}" }
            }
            {presentation.present_findings()}
            for affordance in presence {
                button {
                    key: "{affordance.id}",
                    id: affordance.id.clone(),
                    r#type: "button",
                    onclick: move |_| affordance.invoke(),
                    "{affordance.label}"
                }
            }
        }
    }
}

let controls = ControlRegistry::with_builtins().widget(
    WidgetSymbol::parse("company:text")?,
    Arc::new(TextRenderer),
);
# Ok::<(), Box<dyn std::error::Error>>(())
```

A `render::BoundForm` is a single-mount render plan. Its clones share DOM
identity and must not be mounted concurrently. Bind the `FormHandle` separately
for each concurrent view.

### Headless edit hooks

The hard parts of a text control are not in the widget: buffering an IME
composition until it ends, discarding a half-typed composition when the form is
reset or reinitialized, and putting the canonical text back into the DOM after
the core rejects a keystroke. `use_text_edit` owns all of that so a custom
renderer only places a widget. Call it inside the renderer's own child
component with the `ControlRenderContext` it received; `ControlRenderer::render`
itself is not a hook-safe call site. The built-in string, number, and integer
controls render through the same hook and the same public context.

`use_text_edit(&context)` returns a `TextEdit`:

- `value: ReadSignal<String>` is the text the widget should show right now: the
  composition buffer while composing, else the edit buffer, else the canonical
  text (empty while the value is JSON null, since the core accepts input
  straight into a nullable text control), and empty for a write-only control
  without an edit buffer. It is
  derived through a memo that subscribes to the node, so the first render after
  a transition already shows the new text without the component itself reading
  the node.
- `input: Callback<String>` applies the widget's text. While composing it
  buffers locally and runs no core operation; otherwise it calls
  `ControlActions::input_text`, reports a failure to `on_error`, and
  resynchronises the widget's DOM value to the canonical text.
- `composition_start` and `composition_end` bracket an IME composition; a
  composition that began before a reset or reinitialization is discarded.
- `blur` finishes any composition and marks the control touched.
- `read_only` is true while the node is read-only or the core does not accept
  text input right now, matching `control().read_only` for text controls.

The callbacks keep their identity across renders and `value` is a signal, so a
widget that takes them as props does not re-render per keystroke.

```rust
use dioxus::prelude::*;
use schemaform_dioxus::{ControlRenderContext, ControlRenderer, use_text_edit};

struct PlainTextRenderer;

impl ControlRenderer for PlainTextRenderer {
    fn render(&self, context: ControlRenderContext) -> Element {
        // Hooks belong in the renderer's own component, not in `render` itself.
        rsx! { PlainTextControl { context } }
    }
}

#[component]
fn PlainTextControl(context: ControlRenderContext) -> Element {
    let edit = use_text_edit(&context);
    let presentation = context.presentation();
    let control = context.control();
    rsx! {
        label { r#for: presentation.element_id.clone(), "{presentation.label}" }
        input {
            id: presentation.element_id.clone(),
            name: control.name.clone(),
            value: edit.value,
            readonly: edit.read_only,
            required: control.required,
            "aria-invalid": presentation.invalid,
            "aria-describedby": presentation.described_by(),
            oninput: move |event| edit.input.call(event.value()),
            oncompositionstart: move |_| edit.composition_start.call(()),
            oncompositionend: move |_| edit.composition_end.call(()),
            onblur: move |_| edit.blur.call(()),
        }
        {presentation.present_help()}
        {presentation.present_findings()}
    }
}
```

Boolean, choice, and multiple-choice controls have their own hooks with the same
shape: hook-stable callbacks plus a read signal derived through a memo over the
node.

`use_boolean_edit(&context)` returns a `BooleanEdit`:

- `checked: ReadSignal<Option<bool>>` is the tri-state to display: `Some(true)`
  or `Some(false)` while the current data is a JSON boolean and `None` while it
  is null. A missing or incompatible value reads as `Some(false)`, as the
  built-in checkbox shows it unchecked; a write-only control always reads as
  `None` and never echoes its value.
- `set: Callback<Option<bool>>` applies the widget's state. `None` sets null;
  `Some` reads the operations the core allows at event time and replaces the
  value when replacement is allowed (incompatible data, or a write-only
  control), otherwise sets it. A failure is reported to `on_error` and the
  widget carrying the element id is resynchronised to `checked` (a checkbox's
  `checked` property, or a `select`'s `value` as `"true"`, `"false"`, or `""`);
  a write-only control is resynchronised after every call.
- `blur` marks the control touched.

`use_choice_edit(&context)` returns a `ChoiceEdit`:

- `selected: ReadSignal<Option<ChoiceIdentity>>` is the option to show as
  selected, `None` while no option matches the current data and always for a
  write-only control.
- `options: Vec<ChoiceOption>` lists the options in the core's compiled order
  (an `enum` lists its null option first; a constant choice keeps its authored
  branch order), each with an opaque `identity`, a `label` localized through
  the configured `Localizer` as a keyless message whose fallback is the core's
  compiled label (a constant choice's branch `title`, otherwise the value's
  spelling), an optional `description` (a constant choice's branch
  `description`, unlocalized; `enum` and `const` options have none), `is_null`,
  and `disabled`, which is true when selecting the option right now would be
  rejected by the core (the null option while set null is not allowed; another
  option while neither set nor replace is allowed). The current option is never
  disabled. An untitled null option carries the adapter's
  `schemaform.choice.null` message ("None" by default) instead of the core's
  JSON spelling; a null option with an authored title keeps the title. The
  built-in select renders each option's label and not its description, since an
  HTML `option` has no slot for one; a radio group or a combobox can.
- `select: Callback<Option<ChoiceIdentity>>` applies a selection. The null
  option sets null; another option sets or replaces the value as `set` does
  above; reselecting the current option, `None`, and an unknown identity run no
  core operation. Whenever no operation changed the value, and after every call
  for a write-only control, the widget's `value` property is restored to the
  selected identity (or `""`).
- `blur` marks the control touched.

`use_multiple_choice_edit(&context)` returns a `MultipleChoiceEdit` for a
control of kind `MultipleChoice`: an array the core reports as a multiple choice
(`uniqueItems: true` over a finite item choice — an `enum` or a constant choice).
The node stays an array node: its data is an array, its element id and `name`
are the array's, and its presence affordances are a container's (`Materialize`
while the array is absent, `Replace` while a member is no option, `RemoveValue`
while the array is optional). It is nevertheless a leaf control, so the control
creates its array on the first toggle: checking an option while the array is
absent yields `[value]`, as typing into an absent string yields the string, and
`Materialize` stays offered alongside for a host whose renderer wants the
explicit step. A recognised array never reaches the collection
renderer; it resolves through the control registry like every other control, so
a renderer registered for the kind, or for an exact widget symbol on the node,
owns the whole control.

- `selected: ReadSignal<Vec<ChoiceIdentity>>` lists the options to show as
  checked, in option order: every option that is a member of the current array.
  A repeated member appears once; a member that is no option appears nowhere
  and is shown through `incompatible_value` instead. Empty while the array is
  absent and always for a write-only control.
- `options: Vec<ChoiceOption>` lists the options as `use_choice_edit` does,
  with the same localized labels and descriptions. Every option is `disabled`
  while the core allows no toggle (the control is read-only, or its array would
  have to be created inside an absent parent) or the control is write-only;
  an absent array below a present object disables nothing. `minItems` and
  `maxItems` never disable an option; they remain findings.
- `toggle: Callback<ChoiceIdentity>` toggles one option's membership through
  `ControlActions::toggle_choice`: a member is removed together with every
  duplicate of it (so data that arrived violating `uniqueItems` is repaired by
  one uncheck), a non-member is inserted in option order (checking B then A
  yields `[A, B]`), and on an absent array the first toggle creates the array
  holding that one member. Unchecking the last member leaves `[]`; the
  `RemoveValue` affordance is how absence is reached. An unknown identity runs
  no core operation. A failure is
  reported to `on_error` and the checkbox carrying
  `MultipleChoiceEdit::option_element_id(&identity)` — `{element_id}-{identity}`
  — has its `checked` property restored.
- `blur` marks the control touched.

The built-in renders a `fieldset` carrying the node's element id and a `legend`,
then one native checkbox per option with the option's element id, the node's
`name`, `aria-describedby` and `aria-invalid`, and a
`label[for]`; help, the incompatible-value readout, presence buttons, and
findings follow as in every other built-in control. The fieldset takes
`tabindex="-1"` and `data-focus-first-descendant`, so focusing the node — from
the finding summary after a blocked submission — lands on its first checkbox
while the fieldset stays out of the tab order. A multiple choice presents no
item of its own, so the core attaches findings located at its items (a member
that is no option) to the node too: they are presented inside the fieldset,
describe every checkbox, and focus the same fieldset from the summary. A
read-only multiple choice renders as `output` of its selected labels, as every
read-only kind does.

Required describes presence of the array-valued field, not individual options or
selection cardinality. The legend includes `control().multiple_choice_required_notice`
when present, localized with key `schemaform.multiple-choice.required` and fallback
“Field must be present”. Custom renderers place that text in their legend or an
associated description. Never put `required` or `aria-required` on option checkboxes,
or `aria-required` on the fieldset/group. A required array without `minItems` may
submit as `[]`; an optional array with `minItems: 1` may be absent but is invalid
when present as `[]`. Length bounds remain findings and never disable options.

A widget maps its DOM value back to an identity by looking it up in `options`
with `ChoiceIdentity::as_str`. Constant controls have no hook: render read-only
output from `presentation()`, `control()`, and the node projection's
`display_text()`, which spells the current value as the built-in does (JSON
null as nothing, since a text widget shows this text as what the user edits)
and keeps a write-only value hidden.

The built-in scalar control is itself a `ControlRenderer` built on these hooks
and the public context. `ControlRegistry::with_builtins()` registers
`BuiltinControlRenderer` at `render::BUILTIN_CONTROL_PRIORITY` with a matcher
for every supported semantic kind, so renderer resolution has no built-in
special case: the highest matching priority wins, a tie is
`BindFinding::AmbiguousMatcher`, and a registry created with
`ControlRegistry::empty()` reports `BindFinding::NoMatchingRenderer` for any
control no registration accepts. A host can also register
`BuiltinControlRenderer` under an exact widget symbol or at another priority.

### String formats and browser widgets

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
[the core README](../schemaform/README.md#format-is-an-annotation-unless-asserted)). The form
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

### Structure renderers

Non-control presentation goes through one small trait per structural node kind,
composed in a `StructureRenderers` bundle whose unset slots are the built-ins.
A package implements only the traits it changes and exports a populated bundle;
a host composes slots from several packages with the `with_*` setters and
installs the result with `RenderConfigurationBuilder::structure`. There is no
supertrait over the slots, so a new slot in a later release is additive for
every existing implementation.

Structure renderers are fixed when the form is bound. Unlike presenters and the
localizer they are not signal-swappable: their output is the parent template of
every node, so swapping one would remount every child scope.
`RenderConfiguration::rebind_presentation` leaves them alone; changing a
structure renderer means calling `RenderConfiguration::bind` again.

The first slot is the **form shell**. `ShellRenderer::shell` receives a
`ShellContext` and returns the *contents* of the `<form>` element:

- `form_id` is the id of the adapter-owned `<form>`, which keeps `novalidate`,
  the submit handling, `tabindex="-1"`, and the error-handler context.
- `presentation` is the localized root node presentation: its label comes from
  the root data-schema `title`, and its help from `description`. Without a title,
  the core label falls back to `"Form"` and `label_visible` is false.
- `heading_id`, when present, must be placed on an element containing the root
  label; the adapter associates the form with it through `aria-labelledby`.
  Place `presentation.help`, when present, with its supplied id: the form's
  `aria-describedby` references it. Root findings already appear in `summary`.
- `summary` is the finding summary inside its adapter-owned wrapper
  (`{form_id}-summary`, `role="region"`, a localized `aria-label`,
  `tabindex="-1"`). A blocked gated submission focuses it. It must be placed.
- `body` is every root-level node in definition order, pre-keyed. It must be
  placed.
- `submit` is the submit `Affordance` with the localized submit label and the
  id `{form_id}-submit`. Its `kind` carries the form's submission mode:
  `Submit` for the default gated form, `AdvisorySubmit` for a form in
  `SubmissionMode::Advisory`. `invoke` finalizes edit buffers and prepares
  submission the way the mode says: gated, a ready snapshot reaches `on_submit`
  and a blocked outcome focuses the summary; advisory, the data and its findings
  reach `on_advisory_submit` and no focus moves. An adapter failure reaches
  `on_error` either way. A shell that wants its button to say what it does
  ("Send anyway", or whatever the host's words are) branches on the kind rather
  than reconstructing the rule. Place it either as a `type="submit"` button,
  which submits through the form element, or as any element that calls
  `invoke`; not both on one element.

`BuiltinShell` is the public built-in: an `h1` for a nonempty root title, a
paragraph for root help, summary, body, then a `type="submit"` button carrying
the affordance's id and label. An absent or empty title produces no heading
element or `aria-labelledby` attribute.

Informational capability findings, including ordinary open fixed objects, are
omitted from the adapter's summary and local node presentation. They create no
finding focus actions or `aria-describedby` references. Hosts can still inspect
them in the definition's capability report and the form handle's projections;
warnings and blocking findings retain their normal presentation.

```rust
use dioxus::prelude::*;
use schemaform_dioxus::{
    RenderConfiguration, ShellContext, ShellRenderer, StructureRenderers,
};

struct CardShell;

impl ShellRenderer for CardShell {
    fn shell(&self, context: ShellContext) -> Element {
        let submit = context.submit;
        rsx! {
            if let Some(id) = context.heading_id {
                h2 { id, "{context.presentation.label}" }
            }
            if let Some(help) = context.presentation.help {
                p { id: help.id, "{help.text}" }
            }
            div { class: "card-body", {context.body} }
            div { class: "card-alerts", {context.summary} }
            div { class: "card-actions",
                button {
                    id: submit.id.clone(),
                    class: "btn btn-primary",
                    r#type: "button",
                    onclick: move |_| submit.invoke(),
                    "{submit.label}"
                }
            }
        }
    }
}

let configuration = RenderConfiguration::builder()
    .structure(StructureRenderers::default().with_shell(CardShell))
    .build();
```

`ShellRenderer::shell` runs during rendering and is not a hook-safe call site;
a shell that needs hooks renders a child component and passes the context as
props (`ShellContext` is `PartialEq`). Note what that equality buys: the
`Element` fields of `ShellContext`, `FixedObjectContext`, `CollectionContext`, and
`CollectionItemContext` (`summary`, `body`, `items`, `announcement`,
`children`) are fresh on every render and compare by pointer, so a child
component taking one of these contexts re-renders whenever its host does. The
pattern gives structure renderers a place for hooks, not memoization; only
`ControlRenderContext` compares by value.

The **fixed object** slot replaces the `BuiltinFixedObject` fieldset.
Register a `FixedObjectRenderer` with `StructureRenderers::with_fixed_object`.
Its `fixed_object` method receives a `FixedObjectContext`: `presentation`
contains the localized label, help, findings, incompatible value and authorized
presence actions; `children` contains the already-bound child controls and
layouts. Place it once. Keep the group focusable with its supplied `element_id`
so summary navigation can reach the group as well as its children.

```rust
use dioxus::prelude::*;
use schemaform_dioxus::{FixedObjectContext, FixedObjectRenderer, StructureRenderers};

struct Settings;
impl FixedObjectRenderer for Settings {
    fn fixed_object(&self, context: FixedObjectContext) -> Element {
        let p = context.presentation;
        let described_by = p.described_by();
        let help = p.present_help();
        let findings = p.present_findings();
        rsx! {
            fieldset {
                id: p.element_id, tabindex: "-1",
                "aria-invalid": p.invalid, "aria-describedby": described_by,
                legend {
                    "{p.label}"
                    for action in p.presence { {action.present()} }
                }
                {help}
                if let Some(value) = p.incompatible_value { output { "{value}" } }
                div { class: "settings-fields", {context.children} }
                {findings}
            }
        }
    }
}
let structure = StructureRenderers::default().with_fixed_object(Settings);
```

`Materialize` creates an object from absence or an accepted null. `SetNull`
writes null, `RemoveValue` removes an optional member, and `Replace` repairs
incompatible data. Read-only groups offer no actions.

The **collection** slot controls the chrome of a homogeneous array and of
each of its items. `CollectionRenderer` has two methods. `collection` receives
a `CollectionContext`:

- `presentation` is the array node's presentation. Its `element_id` must be on
  the root element, which should be focusable (`tabindex="-1"`) because the
  container presence affordances focus it. `presence` holds the container
  operations the core allows right now (`Materialize`, `Replace`,
  `RemoveValue`) and `incompatible_value` the serialized data while the value
  is not an array and replaceable.
- `item_label` is the localized singular item noun (the authored item label or
  `{label} item`); `count` is the number of items, the only way to render an
  empty state because `items` is opaque.
- `items` is every item host in order, pre-keyed by instance identity. It must
  be placed.
- `append` is the `Append` affordance (`{element_id}-append`) while the core
  allows appending.
- `announcement` is the adapter-owned live region. It must be placed; wrapping
  it in a visually hidden element is fine. Dropping it silently removes
  screen-reader feedback for every mutation.
- `extensions` are the prepared extension values of the array's UI-schema
  element.

`collection_item` is called from an adapter-owned keyed host, one scope per
item, inside a wrapper `div` that carries `row_id` and `data-array-item`. It
receives a `CollectionItemContext`: `row_id`, one-based `position`, `count`,
`item_label`, `children` (the instantiated item template, which must be
placed), and the four item affordances `insert_before`, `move_up`,
`move_down`, `remove`, each `Some` exactly while the core allows it (and
`move_up`/`move_down` additionally `None` for the first/last item). Item
affordance ids are the item root's id followed by `-insert-before`,
`-move-up`, `-move-down`, `-remove`. Every affordance already performs the
operation, reports failures, announces, and moves focus when invoked; the
renderer must give its triggering element the affordance's `id`, because focus
after a move targets those ids.

The adapter reserves `row_id` (the wrapper), the item root's id inside
`children`, and the affordance ids. A renderer uses `row_id` only as a prefix
for its own ids (`{row_id}-title`); those cannot collide with any adapter id.
When an insert, append, or remove moves focus to an item, the adapter focuses
that item's root (or the first focusable element inside it, then inside the
wrapper), so a renderer may put its buttons before the children without
stealing that focus.

`collection` and `collection_item` are not called together: the collection
re-renders when the array node changes (its structure, data, or findings) while
item hosts memoize on their props, so an edit inside an item re-renders the
control that owns the edited node and not the item host. A renderer that needs
per-item state renders a child component (both contexts are `PartialEq`, with
the caveat above) rather than carrying state between the two calls.

An affordance belongs to the scope that computed it — the item host for item
affordances, the collection for `append`, the control or container for presence, the
form for submit. Once that scope is gone (the item was removed, or the form was
rebound), `invoke()` performs nothing and reports
`HandleError::StaleAffordance` to `on_error`, like any other failed operation.
Renderers still do best to place affordances in the render that hands them out
rather than in state that outlives the node; the report is how a mistake there
shows up, not a mechanism to rely on.

`Affordance::present()` renders an affordance exactly as the built-ins do: a
`button[type="button"]` with the affordance `id`, the built-in's `data-*`
marker for its kind, `aria-label` from `accessible_name`, and `invoke()` on
`onclick`. A renderer that wants its own markup renders the fields itself and
keeps the `id`, the accessible name, and `invoke()` on an event handler.

`BuiltinCollection` is the public built-in: a `fieldset[data-schemaform-array]`
with legend, help, presence buttons, item rows, append button, live region, and
findings; each item renders its children followed by its action buttons.

```rust
use dioxus::prelude::*;
use schemaform_dioxus::{
    Affordance, CollectionContext, CollectionItemContext, CollectionRenderer,
    RenderConfiguration, StructureRenderers,
};

struct CardCollection;

fn action(affordance: Affordance) -> Element {
    rsx! {
        button {
            id: affordance.id.clone(),
            class: "btn btn-sm",
            r#type: "button",
            "aria-label": affordance.accessible_name.clone(),
            onclick: move |_| affordance.invoke(),
            "{affordance.label}"
        }
    }
}

impl CollectionRenderer for CardCollection {
    fn collection(&self, context: CollectionContext) -> Element {
        let presentation = context.presentation;
        let presence = presentation.presence.clone();
        rsx! {
            section {
                id: presentation.element_id.clone(),
                class: "card",
                tabindex: "-1",
                "aria-invalid": presentation.invalid,
                "aria-describedby": presentation.described_by(),
                h3 { "{presentation.label}" }
                {presentation.present_help()}
                for affordance in presence { {action(affordance)} }
                if context.count == 0 { p { class: "empty", "—" } }
                {context.items}
                if let Some(append) = context.append { {action(append)} }
                div { class: "sr-only", {context.announcement} }
                {presentation.present_findings()}
            }
        }
    }

    fn collection_item(&self, context: CollectionItemContext) -> Element {
        let actions = [context.move_up, context.move_down, context.insert_before, context.remove];
        rsx! {
            div { class: "card-row", "aria-labelledby": "{context.row_id}-title",
                header {
                    span { id: "{context.row_id}-title", "{context.item_label} {context.position}" }
                    for affordance in actions.into_iter().flatten() { {action(affordance)} }
                }
                {context.children}
            }
        }
    }
}

let configuration = RenderConfiguration::builder()
    .structure(StructureRenderers::default().with_collection(CardCollection))
    .build();
```

`Localizer` receives a `render::MessageDescriptor` with an optional stable key,
an English fallback, and structured parameters. Authored UI-schema text, schema
labels and help, findings, submit and presence controls, array actions and live
announcements, and write-only replacement chrome all pass through this
interface. Text is rendered as escaped plain text.

## Read-Only Forms

`FormHandle::set_read_only(true)` makes a mounted form read-only as a whole,
for a form that stays visible after it has been answered. It is the core's
read-only form (see
[the core README](../schemaform/README.md#read-only-forms)), so the adapter
follows without extra wiring: every built-in control renders as noninteractive
`output` that stays in the tab order (`tabindex="0"`, as a native `readonly`
input would), so keyboard and screen-reader users can still reach each value; a
custom renderer's read-only presentation should stay focusable too. A
write-only value stays unechoed, no presence or collection
affordance is offered, and the built-in shell omits its submit button.
Submitting does nothing in either submission mode — neither the form's `submit`
event nor a submit affordance a shell kept reaches `on_submit` or
`on_advisory_submit`. Custom renderers see the same state: `control().read_only`
is true, `presentation().presence` is empty, an action returns
`HandleError::UserOperation(OperationNotAllowed)`, and `ShellContext::read_only`
tells a custom shell to omit or disable its submit button.
`FormProjection::read_only` reports the flag. `set_read_only(false)` lifts it.

## Errors And Platform Boundary

| Stage | Public result |
| --- | --- |
| Form construction | `schemaform::FormBuildError` |
| Render preflight | `render::BindError` with structured `render::BindFinding` values |
| Handle and control operations | `HandleError`; a custom renderer routes it to `on_error` with `ControlRenderContext::report` |
| Host transactions | `HandleTransactionError` |
| Submission, `SubmissionMode::Gated` (default) | `SchemaForm::on_submit` for a ready `SubmissionSnapshot`; a blocked outcome presents its findings and focuses the summary, and nothing reaches the host |
| Submission, `SubmissionMode::Advisory` | `SchemaForm::on_advisory_submit` for every submission, with an `AdvisorySubmission`: the form data plus every finding the gated path would have blocked on; the findings are presented and no focus moves |
| Submission, either mode | Optional `SchemaForm::on_error` for adapter failures |

The mode is a `SchemaForm` prop, gated when not set, so a host that says nothing
sees no change. The two submission callbacks carry different types and never
share a channel: an `AdvisorySubmission` is not a `SubmissionSnapshot` and
offers no conversion into one, so a consumer expecting validated data cannot
receive findings-laden data by accident. Switching the prop on a mounted form
takes effect on the next render: the shell is handed the affordance of the new
mode (`AffordanceKind::Submit` or `AffordanceKind::AdvisorySubmit`) and the
form's own `submit` event follows it, while an affordance a shell retained from
an earlier render keeps performing the operation of the kind it was handed out
as, as every affordance does. Finding presenters see the mode too:
`FindingCollectionContext::submission_mode()` reports it for the summary and for
every node-local collection, and a switch re-renders them, so a presenter that
shows advisory findings as warnings reads it from the adapter rather than from a
context its shell provides. Renderers that present a node's findings
themselves — a control that wires blocking findings to `aria-errormessage` only
when they refuse submission, say — read the same mode from
`NodePresentation::submission_mode()`; it is a reactive read, so a control or
structure renderer that calls it while rendering re-renders on a switch.
`FormHandle::prepare_advisory_submission` is the
handle-level call behind the advisory path, with the same borrow-conflict and
disposed-handle semantics as `prepare_submission`; which hosts want which path
is described in
[the core README](../schemaform/README.md#two-submission-paths).

```rust,no_run
use dioxus::prelude::*;
use schemaform::{AdvisorySubmission, FormDefinition};
use schemaform_dioxus::{RenderConfiguration, SchemaForm, SubmissionMode, use_form};
use serde_json::json;

#[component]
fn Draft() -> Element {
    let definition = use_hook(|| FormDefinition::compile(json!({
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "type": "object",
        "properties": { "title": { "type": "string", "minLength": 8 } }
    })).expect("the trusted data schema should compile"));
    let form = use_form(definition, json!({ "title": "Login" }))
        .expect("the form should be created");
    let form_to_bind = form.clone();
    let bound = use_hook(move || RenderConfiguration::default()
        .bind(&form_to_bind)
        .expect("the built-in renderer should bind"));

    rsx! {
        SchemaForm {
            form: bound,
            submission_mode: SubmissionMode::Advisory,
            // Never called in advisory mode: an advisory form produces no validated snapshot.
            on_submit: move |_| {},
            on_advisory_submit: move |submission: AdvisorySubmission| {
                // Save the draft as it stands; decide what to do about its findings.
                let _findings = submission.findings().count();
                println!("{}", submission.form_data());
            },
        }
    }
}
# fn main() {}
```

This package supports client-side rendering. Browser CSR is the tested platform:
the repository's real-DOM suite and interaction matrix run there. Desktop and
mobile WebViews share the same code path — every DOM touch (focus movement and
putting canonical values back into widgets after the core rejects a write) runs
through Dioxus's `document::eval` with fixed scripts — so the suite is evidence
for the scripts, while evidence that each WebView's transport reaches them is
the repository's manual
[desktop smoke checklist](https://github.com/sagikazarmark/schemaform/blob/main/testing/desktop-smoke.md),
run by hand against the demo and recorded per WebView with a date.
SSR, hydration,
transport, authentication, retries, and pending/success lifecycle are outside
its scope.

Three consequences of that bridge are visible to a host:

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

It inherits the core trust boundary: data schemas must be application-trusted
for evaluator work, referenced resources are supplied in memory, and structural
limits are not hostile-schema execution containment. It also inherits the core
capability boundary: scalar controls and fixed-object properties may accept
null, while nullable arrays and nullable object items are capability-blocking.

## Feature Flags

The crate has no public Cargo features. Repository qualification hooks are
enabled through a `--cfg` and cannot be activated through dependency feature
unification or `--all-features`.

Depending on this crate enables `serde_json/arbitrary_precision` for every
`serde_json` user in the build, because the core does and Cargo unifies features
per crate. Nothing in the adapter adds to that effect, and nothing can remove
it. Hosts that decode their own wire protocol from text into
`#[serde(tag = "…")]`, `#[serde(untagged)]`, or `#[serde(flatten)]` types with
float fields, or through default-on-error wrappers around them — which may then
fail to decode or silently drop those fields — should read
[what changes for the host's own decoding and how to guard against it](../schemaform/README.md#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build)
in the core README.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](../../LICENSE-APACHE) or <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](../../LICENSE-MIT) or <http://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
