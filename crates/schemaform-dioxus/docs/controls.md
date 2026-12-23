# Custom controls

## Render the whole control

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
  [String formats and browser widgets](../README.md#string-formats-and-browser-widgets)).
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

## Choose a renderer

The built-in scalar control is itself a `ControlRenderer` built on these hooks
and the public context. `ControlRegistry::with_builtins()` registers
`BuiltinControlRenderer` at `render::BUILTIN_CONTROL_PRIORITY` with a matcher
for every supported semantic kind, so renderer resolution has no built-in
special case: the highest matching priority wins, a tie is
`BindFinding::AmbiguousMatcher`, and a registry created with
`ControlRegistry::empty()` reports `BindFinding::NoMatchingRenderer` for any
control no registration accepts. A host can also register
`BuiltinControlRenderer` under an exact widget symbol or at another priority.

Homogeneous array composition remains adapter-owned: item identity, keying,
focus after a mutation, and live-region announcements are never delegated. The
array's controls and layout are replaced through the `CollectionRenderer`
[structure slot](structure.md#collections), not through a widget.
Array-level exact widget requests are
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

## Register an exact widget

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
use dioxus::prelude::*;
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
                    "aria-label": affordance.accessible_name.clone(),
                    onclick: move |_| affordance.invoke(),
                    "{affordance.label}"
                }
            }
        }
    }
}

fn controls() -> Result<ControlRegistry, Box<dyn std::error::Error>> {
    let controls = ControlRegistry::with_builtins().widget(
        WidgetSymbol::parse("company:text")?,
        Arc::new(TextRenderer),
    );
    Ok(controls)
}
```

Pass the registry to `RenderConfiguration::builder().controls(controls()?).build()`
before binding the form. Use this example for ordinary text only; use the
hooks below for write-only controls.

## Headless edit hooks

### Text and IME composition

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

### Booleans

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

### Single choice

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

### Multiple choice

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

### Choice identities and constants

A widget maps its DOM value back to an identity by looking it up in `options`
with `ChoiceIdentity::as_str`. Constant controls have no hook: render read-only
output from `presentation()`, `control()`, and the node projection's
`display_text()`, which spells the current value as the built-in does (JSON
null as nothing, since a text widget shows this text as what the user edits)
and keeps a write-only value hidden.
