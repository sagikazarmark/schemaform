# Compilation, validation and submission

## Parse and compile trusted input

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
provided by the application. The compiler resolves local references, canonical
`$id` values, relative cross-resource references and named anchors. See the
[resource graph examples](../tests/anchored_resource_graph_facade.rs).

### Diagnose unsupported editing

Strict `compile()` rejects blocking capability findings. Call `analyze()` to
inspect the definition and located findings together. Unsupported regions
remain blocked for gated submission; validation still uses the original
schema. Both paths reject qualification errors such as unresolved references.
Compatible `allOf` branches can contribute controls, requiredness, constraints
and provenance without merging the schema documents.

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

## Outcomes and errors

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

### Apply findings from a server

Capture `form.view().data_revision()` with the request. When the response
arrives, call `form.apply_external_findings` with an `ExternalFindingBatch`
for that revision and source. A batch replaces that source's findings only;
stale revisions are rejected and finite count and byte limits apply. A
finding without an exact control binding attaches to the root. See the
[external findings tests](../tests/external_submission_facade.rs).

## Two submission paths

Compare [validated submission](../examples/quickstart.rs) with
[saving an invalid draft](../examples/advisory_submission.rs).

| | `prepare_submission` | `prepare_advisory_submission` |
| --- | --- | --- |
| Returns | `SubmissionOutcome::Ready(SubmissionSnapshot)` or `SubmissionOutcome::Blocked(SubmissionBlockers)` | `AdvisorySubmission`: form data plus every finding the gated path would have blocked on |
| Refuses on | Parse blockers, validation findings, indeterminate validation, blocking capability findings, blocking external findings | Nothing; the same findings are reported as advisories |
| Data when blockers exist | None | The current form data, which may violate the data schema |
| Unparseable edit buffers | Block | Stay out of the data and are reported as parse findings |
| Use for | A snapshot with valid data, its revision and the definition fingerprint | Incomplete drafts, server-side validation or protocol probes that deliberately send invalid data |

Both paths prepare identically: they mark submission attempted, finalize
parseable edit buffers, and return a `Transition` the caller must process
because submission-only findings may have become visible. An
`AdvisorySubmission` is a different type from `SubmissionSnapshot` and offers
no conversion into one, so consumers expecting validated data cannot receive
findings-laden data by accident. The engine never commits unparseable numeric
text as a string; what to send for a member that could not be parsed is the
host's decision about its own wire format.

## Protocol-profile schemas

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
the protocol meant. See [the untyped root example](../examples/untyped_root.rs).

## Assert string formats

By default `format` is collected as an annotation and never asserted, as Draft
2020-12's default vocabulary has it: a string that does not look like its
`format` is valid, and no finding is raised for it. The annotation reaches
adapters through `DataSchemaAnnotations::formats`. The Dioxus adapter's built-in
string control uses it to pick the browser widget — `email`, `url`, `date` — and
takes `date-time` and `time` as RFC 3339 text, since no browser widget writes a
zone offset; its README records the
[mapping, the host override, and why `date-time` has no picker](../../schemaform-dioxus/README.md#string-formats-and-browser-widgets).
That is presentation only: the data stays the string the user entered.
To enforce formats, pass an explicit list to `FormCompiler::assert_formats`
as in [the format example](../examples/format_assertion.rs).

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
