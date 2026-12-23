# Structure renderers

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

## Form shell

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
            if !context.read_only {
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

## Fixed objects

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

## Collections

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

### Affordance lifetime and markup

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

### Render rows as cards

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
