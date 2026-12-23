# Schemaform documentation

Start with the [core crate](../crates/schemaform/README.md) to work with
JSON in Rust, or the [Dioxus adapter](../crates/schemaform-dioxus/README.md)
to build a browser form. Try the [live demo](https://schemaform-demo.dioxus.cc/)
or [run it locally](../demo/README.md#run-locally).

## Compile a trusted schema

| I want to… | Read | Example |
|---|---|---|
| Check the supported shapes and trust requirements | [Capability boundary](../README.md#capability-boundary) · [Security considerations](../README.md#security-considerations) | [First form](../crates/schemaform/examples/quickstart.rs) |
| Parse JSON and resolve resources without I/O | [Compilation](../crates/schemaform/docs/validation.md#parse-and-compile-trusted-input) | [Resource graphs](../crates/schemaform/tests/anchored_resource_graph_facade.rs) |
| Supply a protocol's dialect and root type | [Protocol defaults](../crates/schemaform/docs/validation.md#protocol-profile-schemas) | [Untyped root](../crates/schemaform/examples/untyped_root.rs) |
| Require an email or date-time format | [Format assertions](../crates/schemaform/docs/validation.md#assert-string-formats) | [Opt-in validation](../crates/schemaform/examples/format_assertion.rs) |
| Check how exact numbers affect other JSON decoders | [Build-wide `serde_json` behavior](../crates/schemaform/README.md#serde_jsonarbitrary_precision-is-enabled-for-the-whole-build) | [Host decoding recipe](../crates/schemaform/tests/fixtures/host_wire_recipe.rs) |

## Edit, validate and submit data

| I want to… | Read | Example |
|---|---|---|
| Distinguish missing, null and seeded values | [Defaults and presence](../crates/schemaform/docs/forms.md#defaults) | [Seed defaults](../crates/schemaform/examples/seeded_defaults.rs) |
| Offer a single or multiple choice | [Finite choices](../crates/schemaform/docs/forms.md#finite-choices) | [Edit selections](../crates/schemaform/examples/finite_choices.rs) |
| Diagnose a failed operation | [Core outcomes and errors](../crates/schemaform/docs/validation.md#outcomes-and-errors) · [Adapter errors](../crates/schemaform-dioxus/docs/submission.md#errors-and-outcomes) | [Core examples and commands](../crates/schemaform/README.md#examples) |
| Attach server feedback to a data revision | [External findings](../crates/schemaform/docs/validation.md#apply-findings-from-a-server) | [Replace a batch](../crates/schemaform/tests/external_submission_facade.rs) |
| Decide whether invalid data can leave the form | [Gated vs. advisory](../crates/schemaform/docs/validation.md#two-submission-paths) · [Dioxus callbacks](../crates/schemaform-dioxus/docs/submission.md#submission) | [Core draft](../crates/schemaform/examples/advisory_submission.rs) · [Dioxus draft](../demo/src/examples/advisory.rs) |
| Keep a submitted form visible | [Read-only core](../crates/schemaform/docs/forms.md#read-only-forms) · [Read-only UI](../crates/schemaform-dioxus/docs/submission.md#read-only-forms) | [Preview form state](../crates/schemaform-dioxus/docs/submission.md#live-previews) |

## Render and customize a Dioxus form

| I want to… | Start here |
|---|---|
| Bind and mount a form | [Form state and lifecycle](../crates/schemaform-dioxus/docs/submission.md) · [WASM example](../crates/schemaform-dioxus/examples/dioxus_quickstart.rs) |
| Arrange fields, grids and tabs | [UI schema v1](../README.md#ui-schema) · [Meta-schema](../ui-schema-v1.schema.json) · [Authored layout](../demo/src/examples/ui_schema.rs) |
| Choose a browser input type | [String formats and widget overrides](../crates/schemaform-dioxus/README.md#string-formats-and-browser-widgets) |
| Register a widget or handle input composition | [Control renderers](../crates/schemaform-dioxus/docs/controls.md) · [Headless edit hooks](../crates/schemaform-dioxus/docs/controls.md#headless-edit-hooks) |
| Replace the shell, object groups or array rows | [Structure renderers](../crates/schemaform-dioxus/docs/structure.md) · [Array example](../demo/src/examples/arrays.rs) |
| Translate labels or change how errors appear | [Localization and finding presenters](../crates/schemaform-dioxus/docs/localization.md) |
| Use daisyUI widgets | [Demo renderer](../demo/src/components/schemaform_daisyui/README.md) · [Example form](../demo/src/examples/daisyui.rs) |
| Check focus and rejected-write recovery | [Browser requirements](../crates/schemaform-dioxus/README.md#platform-support) · [Desktop demo](../demo/README.md#desktop) · [WebView evidence](../testing/desktop-smoke.md#results) |

## Reference

- [Glossary](../CONTEXT.md)
- [`schemaform` 0.11.0 API](https://docs.rs/schemaform/0.11.0/schemaform/)
- [`schemaform-dioxus` 0.11.0 API](https://docs.rs/schemaform-dioxus/0.11.0/schemaform_dioxus/)
- [Release notes](https://github.com/sagikazarmark/schemaform/releases)
