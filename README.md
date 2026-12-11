# openui-godot

**Native OpenUI Lang 1.0 parser, streaming runtime, and Godot 4 Control renderer — written in 100% pure GDScript with zero external dependencies.**

Built for the [OpenUI Burn The Chat Buildathon](https://www.burnthechat.com/) (Renderer Track).

| Spec Conformance | Streaming | Native Controls | Dependencies |
| --- | --- | --- | --- |
| **59 / 59 (100%)** official OpenUI 1.0 fixtures | Incremental chunk-by-chunk parser + forward refs | **28 native Godot 4 Controls** + GPU `_draw()` charts | **Zero** (pure GDScript 4) |

---

## Screenshots (Live Godot 4.7 Render)

| Mid-Stream Rendering (56%, 0.18 ms parse) | Red Alert Mutating Live Game World |
| :---: | :---: |
| ![Streaming Tactical](docs/screenshots/01-streaming-tactical.png) | ![Red Alert](docs/screenshots/02-tactical-red-alert.png) |

| Client-Side `@Filter`, `@Sort`, `@Sum` Cargo Manifest | Native `_draw()` LineChart + Live Hyperspace Warp |
| :---: | :---: |
| ![Cargo Manifest](docs/screenshots/03-cargo-manifest.png) | ![Warp Hyperspace](docs/screenshots/04-warp-hyperspace.png) |

---

## What It Implements

### 1. Complete OpenUI Lang 1.0 Engine (`addons/openui/core/`)
- **Lexer & Pratt Expression Parser** (`openui_lexer.gd`, `openui_expressions.gd`): full operator precedence, ternary expressions (including multiline ternaries across streaming chunks), member access & array plucking (`rows.price`, `matrix.0`), object/array literals, `@` calls, `$state` references and assignments.
- **Incremental Streaming Parser** (`openui_streaming_parser.gd`): `auto_close()` for truncated strings/brackets, fence & comment stripping, forward-reference hoisting, watermarked statement caching, and exact batch-vs-streaming parity.
- **Schema-Aware Materializer & Validator** (`openui_materialize.gd`, `openui_validation.gd`): validates against standard Library JSON Schema with all 10 OpenUI 1.0 error codes (`unknown-component`, `missing-required`, `null-required`, `type-mismatch`, `excess-args`, `inline-reserved`, `unknown-function`, `query-cycle`, `no-root`, `runtime-error`), plus form field validation rules (`required`, `email`, `url`, `numeric`, `min`, `max`, `minLength`, `maxLength`, `pattern`).
- **Reactive Runtime & Evaluator** (`openui_store.gd`, `openui_evaluator.gd`, `openui_runtime.gd`): reactive `$variable` store with pristine defaults, two-way bindings, form scoping, `Query()` / `Mutation()` tool provider execution, all 14 built-in functions (`@Count`, `@First`, `@Last`, `@Sum`, `@Avg`, `@Min`, `@Max`, `@Sort`, `@Filter`, `@Round`, `@Abs`, `@Floor`, `@Ceil`, `@Each`), custom library `@` functions, `Action([...])` plans (`@Set`, `@Reset`, `@Run`, `@ToAssistant`, `@OpenUrl`, and custom `@Name` actions), edit-patch merging (`openui_merge.gd`), stored message `]]>openui:` protocol (`openui_message.gd`), and tree-to-OpenUI roundtrip serialization (`openui_serialize.gd`).

### 2. Native Godot 4 Renderer (`addons/openui/renderer/`)
- Drop-in `OpenUIRenderer` (`VBoxContainer`) node — renders directly into native Godot `Control` nodes (`PanelContainer`, `GridContainer`, `TabContainer`, `LineEdit`, `OptionButton`, `HSlider`, `CheckBox`, `ProgressBar`, `Button`).
- **Custom GPU-accelerated `_draw()` chart Controls** (`openui_charts.gd`): `BarChart`, `LineChart`, `RadialGauge`, and `Sparkline` with anti-aliased polylines, arcs, gridlines, and legends.
- **Non-blocking SSE Streaming Client** (`openui_gateway_client.gd`): connects straight from Godot to OpenUI Gateway (`api.thesys.dev`), OpenAI, or Nebius Token Factory over TLS and feeds tokens into `OpenUIRenderer.push_chunk()`.

---

## Install & Run

### Add to Your Godot 4 Project
1. Copy `addons/openui/` into your project's `addons/` directory.
2. Enable **OpenUI** in **Project → Project Settings → Plugins**.
3. Drop an `OpenUIRenderer` node into any scene:

```gdscript
var ui := OpenUIRenderer.new()
add_child(ui)
ui.setup() # loads all 28 default native Godot components
ui.action_triggered.connect(func(ev): print("Action: ", ev))

# Stream chunks as they arrive from any LLM:
ui.push_chunk('root = Card([CardHeader("All green"), Stat("Tests", "59/59", "emerald"), Button("Ship it", @ToAssistant("Ship it"), "primary")])\n', true)
```

### Run the Starship Bridge Example Scene
```bash
godot --path .
```
Set `THESYS_API_KEY=<your-key>` before launching to stream custom bridge prompts live from OpenUI Gateway; without a key, the 4 built-in missions stream authentic OpenUI Lang 1.0 token-by-token.

### Run the Official OpenUI Lang 1.0 Conformance Suite Headlessly
```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/run_conformance.gd
```
Expected output:
```text
============================================================
OpenUI Lang 1.0 Conformance (Godot 4 GDScript): 59 / 59 PASSED
============================================================
```

## License

MIT. Conformance fixtures in `tests/fixtures/` are from the official [OpenUI 1.0 specification](https://github.com/thesysdev/openui) (Apache-2.0).
