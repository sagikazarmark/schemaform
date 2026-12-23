# Schemaform demo

**Edit a JSON Schema and see [Schemaform](../README.md) turn it into a working Dioxus form.**

Try a generated form first, then change its layout, validation rules or
controls. The playground lets you edit both schemas without rebuilding the app.

[Live demo](https://schemaform-demo.dioxus.cc/) · [Project](../README.md) · [Documentation](../docs/README.md) · [API reference](https://docs.rs/schemaform/0.10.0/schemaform/)

[![A JSON schema open beside the generated profile form in the playground](../docs/images/preview.png)](https://schemaform-demo.dioxus.cc/playground)

## Try it

1. Open the [playground](https://schemaform-demo.dioxus.cc/playground). Find **Display name** in the form preview.
2. In **JSON schema**, change the title `"Display name"` to `"Nickname"`. Leave the property key `"name"` alone.
3. Select **Apply schemas**. The first field now reads **Nickname**.
4. Open **UI schema** and find `/name`. It still points to the same property, even though its label changed.

## Examples

| Example | What to try | Source |
|---|---|---|
| [Generated controls](https://schemaform-demo.dioxus.cc/generated) | Compare a minimal form with one that generates several control types | [Minimal](src/examples/minimal.rs) · [Generated](src/examples/generated.rs) |
| [Arrays](https://schemaform-demo.dioxus.cc/arrays) | Add two items, edit one and move it. Its value follows it. | [Rust](src/examples/arrays.rs) |
| [Presentation](https://schemaform-demo.dioxus.cc/presentation) | Switch tabs to see how a UI schema groups fields | [Rust](src/examples/ui_schema.rs) |
| [Advisory submission](https://schemaform-demo.dioxus.cc/advisory) | Select **Save draft** to see how the app receives incomplete data alongside validation findings | [Rust](src/examples/advisory.rs) |
| [daisyUI](https://schemaform-demo.dioxus.cc/daisyui) | Follow a validation message back to its field | [Rust](src/examples/daisyui.rs) |
| [Right-to-left layout](https://schemaform-demo.dioxus.cc/daisyui/rtl) | Compare the alignment of the same controls | [Rust](src/examples/daisyui.rs) |
| [Built-in controls](https://schemaform-demo.dioxus.cc/daisyui/builtin) | Compare the same form without the daisyUI renderer | [Rust](src/examples/daisyui_builtin.rs) |
| [Playground](https://schemaform-demo.dioxus.cc/playground) | Edit the data and UI schemas together | [Rust](src/examples/editor.rs) |

## Run locally

Install [devenv](https://devenv.sh/getting-started/) and run this from the
repository root:

```bash
devenv up demo:serve
```

Open the address printed by `dx` (the first free port starting at 8080).
Visit `/playground` for the editors and preview.

### Without devenv

Install Rust with the `wasm32-unknown-unknown` target, a wasm-capable Clang,
Node.js, npm and [Just](https://just.systems/). From `demo/`, run:

```bash
cargo install dioxus-cli --version 0.7.10 --locked
just build-assets
just serve
```

For live CSS updates, run `just watch-assets` in another terminal in `demo/`.

### Desktop

To open the gallery in a native window, run these commands from `demo/`
in the repository's `devenv shell` or with the tools above:

```bash
just build-assets
just serve --platform desktop
```

On Linux, the shell supplies GTK 3, WebKitGTK 4.1, libsoup 3, OpenSSL and
libxdo. macOS uses WKWebView and Windows uses WebView2. Check the `dx` log
for `form operation failed` if a form stops responding.

## Source code

| Location | Description |
|---|---|
| [daisyUI renderer](src/components/schemaform_daisyui/README.md) | How the gallery renders controls, arrays, the form shell and validation summaries |
| [Form styles](src/forms.css) | How the gallery themes built-in layouts, groups and tabs |

## Further reading

- [Build a form in Rust](../README.md#quick-start)
- [Check which schemas are supported and why they must be trusted](../README.md#capability-boundary)
- [Render a form in Dioxus](../crates/schemaform-dioxus/README.md#quick-start)
