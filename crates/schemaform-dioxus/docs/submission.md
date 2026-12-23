# Form state, submission and errors

## Create and bind a form

`use_form` constructs one browser-local `FormHandle`. It never seeds defaults:
absent optional members stay absent until the user or the host puts something
there. `use_form_with_defaults` is the same hook over the core's
`create_form_with_defaults`, for a host that wants every absent leaf control
(scalar, choice, or multiple choice) seeded from its property-level data-schema
`default` at creation; the seeded data is the baseline, so
those controls start neither touched nor dirty and `reset` restores them. The
core guide's [Defaults](../../schemaform/docs/forms.md#defaults) section records what
is and is not seeded and why the library never seeds on its own.

`RenderConfiguration::bind` performs definition-stable renderer and extension
preflight before mounting. `SchemaForm` calls `on_submit` only for a ready
snapshot; blocked submission updates finding presentation and focus instead.
That is the default, gated `SubmissionMode`; a host that decides validity itself
sets `submission_mode: SubmissionMode::Advisory` and receives every submission
through `on_advisory_submit` instead (see
[Submission](#submission) below).
Adapter operation failures are reported through the optional `on_error`
callback and are dropped when it is not set.

A `render::BoundForm` is a single-mount render plan. Its clones share DOM
identity and must not be mounted concurrently. Bind the `FormHandle` separately
for each concurrent view.

## Live previews

`form.reader().snapshot()` subscribes to form transitions and returns one owned
`FormSnapshot`. It includes `data_revision`, `state_revision`, canonical
`form_data`, `blocked_edits`, the core `validation_outcome`, and
`has_blocking_findings`. The flag includes hidden validation and external
findings, parse blockers, indeterminate validation and blocking capability
findings. Reading leaves submission state, edit buffers and visibility alone.

```rust
use dioxus::prelude::*;

fn use_preview(form: schemaform_dioxus::FormHandle) {
    let reader = form.reader();
    let preview = use_memo(move || reader.snapshot());
    if let Ok(state) = preview() && !state.has_blocking_findings {
        println!("{}", state.form_data);
    }
}
```

For example, typing `5.` into a number keeps `5` in the JSON. Its `BlockedEdit`
holds the exact `text`, parse `kind`, stable `target` and current `binding`,
which follows an array item when moved. Use `reader.read()` for visible
findings without cloning the JSON, or `reader.form_data()` for a nonreactive copy.

## Read-only forms

`FormHandle::set_read_only(true)` makes a mounted form read-only as a whole,
for a form that stays visible after it has been answered. It is the core's
read-only form (see
[the core guide](../../schemaform/docs/forms.md#read-only-forms)), so the adapter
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

## Errors and outcomes

| Stage | Public result |
| --- | --- |
| Form construction | `schemaform::FormBuildError` |
| Render preflight | `render::BindError` with structured `render::BindFinding` values |
| Handle and control operations | `HandleError`; a custom renderer routes it to `on_error` with `ControlRenderContext::report` |
| Host transactions | `HandleTransactionError` |
| Submission, `SubmissionMode::Gated` (default) | `SchemaForm::on_submit` for a ready `SubmissionSnapshot`; a blocked outcome presents its findings and focuses the summary, and nothing reaches the host |
| Submission, `SubmissionMode::Advisory` | `SchemaForm::on_advisory_submit` for every submission, with an `AdvisorySubmission`: the form data plus every finding the gated path would have blocked on; the findings are presented and no focus moves |
| Submission, either mode | Optional `SchemaForm::on_error` for adapter failures |

Handle operations are fallible because host callbacks can re-enter a handle.
Borrow conflicts return `HandleError::BorrowConflict` or
`HandleTransactionError` rather than panicking. Core transaction closure and
commit failures remain available through the transaction error variant. A
handle retained after the Dioxus scope that created it is unmounted returns
`HandleError::Disposed` before reading or mutating core state; render preflight
reports the corresponding `BindFinding::Disposed`.

## Submission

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
[the core guide](../../schemaform/docs/validation.md#two-submission-paths).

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
```
