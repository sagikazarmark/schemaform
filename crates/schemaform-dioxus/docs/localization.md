# Localization and finding presenters

`Localizer` receives a `render::MessageDescriptor` with an optional stable key,
an English fallback, and structured parameters. Authored UI-schema text, schema
labels and help, findings, submit and presence controls, array actions and live
announcements, and write-only replacement chrome all pass through this
interface. Text is rendered as escaped plain text.

## Translate a label

Install a synchronous `Localizer` on the configuration before binding. For
example, translate the submit button and keep all other messages intact:

```rust
use std::sync::Arc;
use schemaform_dioxus::{Localizer, MessageDescriptor, RenderConfiguration};

struct French;

impl Localizer for French {
    fn localize(&self, message: &MessageDescriptor) -> String {
        match message.key.as_deref() {
            Some("schemaform.submit.label") => "Envoyer".to_owned(),
            _ => message.fallback.clone(),
        }
    }
}

let configuration = RenderConfiguration::builder()
    .localizer(Arc::new(French))
    .build();
```

Load translations outside rendering. Return plain text promptly, without
mutating the form. Preserve the fallback for unknown keys and literal text.
Use `message.parameters` to interpolate values such as item positions.

## Finding summaries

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

## Change presentation on a mounted form

Install a `FindingCollectionPresenter` with `local_presenter` for inline
messages or `summary_presenter` for the whole form. The presenter receives
prepared messages and focus actions, not a form handle. Preserve finding
IDs for `aria-describedby`, and use the provided actions to focus targets.
Read `FindingCollectionContext::submission_mode()` to distinguish advisory
findings from blockers.

Call `configuration.rebind_presentation(&bound)` with the new configuration
to update both presenters and the localizer without changing form state or
DOM identity. Changing control or structure renderers, extensions or the grid
breakpoint requires a new `bind`. See [structure renderers](structure.md).
