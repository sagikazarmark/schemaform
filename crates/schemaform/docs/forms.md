# Editing form data

## Defaults

JSON Schema's `default` is an annotation. It reaches presentation as
`DataSchemaAnnotations::defaults` and shapes a control's `creation_seed`.
By default, `create_form` and `FormBuilder` leave absent members absent.

- Materialize an absent optional container explicitly. Editing a child cannot
  decide which missing parents to create.
- Edit a leaf to create it. Typing creates an absent scalar. The first toggle
  creates a [multiple choice](#finite-choices) even though its data is an array.

For a fixed-object property with `"type": ["object", "null"]`, `set_null`
writes JSON null, `materialize` turns absence or null into the object creation
seed (a unique object default or `{}`), and `remove_value` removes the member
when optional. Requiredness rules out removal, not null. Descendant edits
require an existing object; setting it to null discards their buffers and
retires any nested array items.

`create_form_with_defaults` (and `FormBuilder::seed_defaults`) seeds at
creation, and the seeded data is the baseline: seeded controls are neither
touched nor dirty, `reset` restores the seeded data, and the revisions start
where an equivalently seeded `create_form` would. The rules are:

- Every absent leaf control — scalar, choice, or multiple choice — inside an
  object the data already holds is seeded from its property-level `default`.
  A multiple choice with `"default": ["a"]` starts as `["a"]`, just as a string
  with `"default": "Ada"` starts as `"Ada"`.
- Containers are outside this policy: an absent optional object — `shipping`
  in the [example](../examples/seeded_defaults.rs) — or plain homogeneous
  array stays absent even with its own `default`. Item-level defaults apply
  only within existing items.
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

## Finite choices

See [the runnable choice example](../examples/finite_choices.rs) for how to
inspect options and edit by value.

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

## Read-only forms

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
