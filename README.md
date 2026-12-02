# foundation-models

Safe, idiomatic Rust bindings for Apple's [FoundationModels](https://developer.apple.com/documentation/foundationmodels) framework — the on-device large language model that ships with Apple Intelligence on macOS 26+.

## Features

- **Sessions and multi-turn chat** — create, restore, inspect, and persist `LanguageModelSession`s
- **Streaming** — text deltas and structured-generation snapshots
- **Cancellation** — dropping a future, or leaving a stream early, cancels the generation; the next request on the session waits for it to wind down instead of failing with `ConcurrentRequests`
- **Async API** — executor-agnostic `Future` wrappers for `respond(to:)`, `respond(to:generating:)`, and adapter lifecycle (see `async_api` module)
- **Tool calling** — register Rust callbacks as `FoundationModels` `Tool`s
- **Structured generation** — JSON-schema validation, dynamic schemas, string-choice schemas, array guides, explicit nil-representation helpers, and Rust `Generable` traits
- **Structured content helpers** — typed `GenerationId`, string-backed `Decimal`, `GeneratedContentKind`, and generated-content builders with optional IDs
- **System model configuration** — availability, use cases, guardrails, locales, adapter handles, context size, and async token counting
- **Transcript support** — typed transcript inspection plus raw JSON round-tripping
- **Response / tool definitions** — `ResponseFormat::generating`, inferred `Tool::generable`, and transcript `ToolDefinition` helpers
- **Typed error metadata** — `FMError` accessors for recovery suggestions, refusal helpers, tool-call details, and generation/schema/adapter-error contexts
- **Feedback attachments** — full `LanguageModelFeedback` issue/sentiment support

## Requirements

- macOS 26.0 or newer (build host **and** runtime)
- Xcode 26 SDK
- Apple Intelligence enabled in System Settings
- Apple Silicon

Build a macOS binary that uses this crate with a deployment target of macOS 26.0 or later. The
Swift bridge uses Swift concurrency. Rust builds binaries for macOS 11.0 on Apple silicon and for
macOS 10.12 on `x86_64` by default. With these targets, the binary loads the Swift runtime
through `@rpath` and stops at launch with an error such as
`Library not loaded: @rpath/libswift_Concurrency.dylib`. Set `MACOSX_DEPLOYMENT_TARGET=26.0` in
the environment, or set it for the project in `.cargo/config.toml`:

```toml
[env]
MACOSX_DEPLOYMENT_TARGET = "26.0"
```

Cargo does not link the binary again when only this variable changes, so run `cargo clean`
after you set it.

## Installation

```toml
[dependencies]
foundation-models = { version = "0.12.3", features = ["macos_26_0"] }
```

## Async API

Enable the `async` feature to get executor-agnostic `Future` wrappers that
work with any async runtime (Tokio, async-std, smol, pollster, …):

```toml
[dependencies]
foundation-models = { version = "0.12.3", features = ["macos_26_0", "async"] }
```

```rust,no_run
use foundation_models::{LanguageModelSession, SystemLanguageModel};
#[cfg(feature = "async")]
use foundation_models::async_api::AsyncSession;

# fn main() -> Result<(), Box<dyn std::error::Error>> {
if !SystemLanguageModel::is_available() { return Ok(()); }
#[cfg(feature = "async")]
pollster::block_on(async {
    let session = LanguageModelSession::new()?;
    let reply = AsyncSession::new(&session).respond("Name three Norse gods.")?.await?;
    println!("{}", reply.content);
    Ok::<(), Box<dyn std::error::Error>>(())
})?;
# Ok(())
# }
```

| Type | Apple API |
|------|-----------|
| `AsyncSession::respond` | `LanguageModelSession.respond(to:)` |
| `AsyncSession::respond_generating` | `LanguageModelSession.respond(to:generating:)` |
| `AsyncAdapter::from_name` | `SystemLanguageModel.Adapter init(name:)` |
| `AsyncAdapter::compatibility` | `Adapter.compatibleAdapterIdentifiers(name:)` |
| `AsyncAdapter::compile` | `SystemLanguageModel.Adapter.compile()` |
| `SystemLanguageModel::token_count` | `SystemLanguageModel.tokenCount(for:)` |
| `ConfiguredSystemLanguageModel::token_count_for_{instructions,tools,schema,transcript}` | `SystemLanguageModel.tokenCount(for:)` overloads (macOS 26.4+) |

Futures own everything they need, so a session may be dropped while one is
pending. Dropping a future cancels its generation, and async errors keep their
`FMError` variant and metadata.

> **Tier 2 note:** `LanguageModelSession.streamResponse(to:)` is an `AsyncSequence`
> (multi-fire stream). It is deferred to Tier 2. Use `LanguageModelSession::stream`
> for synchronous streaming today.

## Quick start

```rust,no_run
use foundation_models::prelude::*;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    if !SystemLanguageModel::is_available() {
        eprintln!("Unavailable: {:?}", SystemLanguageModel::availability());
        return Ok(());
    }

    let session = LanguageModelSession::with_instructions(
        "Answer in a single concise sentence.",
    )?;
    let reply = session.respond("Why is the sky blue?")?;
    println!("{reply}");
    Ok(())
}
```

## Tool calling

```rust,no_run
use foundation_models::prelude::*;
use serde::Deserialize;

#[derive(Deserialize)]
struct EchoArgs {
    message: String,
}

# fn main() -> Result<(), Box<dyn std::error::Error>> {
let schema = GenerationSchema::from_dynamic(
    DynamicGenerationSchema::object("EchoArgs").with_property(
        "message",
        DynamicGenerationProperty::new(DynamicGenerationSchema::string()),
    ),
    [],
)?;

let tool = Tool::json("echo", "Echo the provided message.", schema, |args: EchoArgs| {
    Ok(args.message)
});

let session = LanguageModelSession::builder()
    .instructions("Use tools when explicitly asked.")?
    .tool(tool)
    .build()?;

let reply = session.respond_prompt(
    "Use the echo tool exactly once with the message 'hello from Rust'.",
)?;
println!("{reply}");
# Ok(())
# }
```

Tool handlers run on a dispatch queue rather than on Swift's cooperative
thread pool, so a handler may block or call a synchronous `respond`. The Swift
session owns its tools and keeps them alive for as long as it can call them.

## macOS 27.0 APIs

Use `GenerationOptions::with_tool_calling_mode` with `ToolCallingMode::Allowed`,
`ToolCallingMode::Required`, or `ToolCallingMode::Disallowed` to set the tool mode
for a request. Leave the mode unset to use the model default. An explicit mode
returns `FMError::ModelUnavailable` without the macOS 27.0 SDK and runtime.

Use `LanguageModelSession::stream_snapshots` for full text snapshots.
Use `LanguageModelSession::stream_generated_snapshots` for structured snapshots.
Each `StreamSnapshot` has an optional `usage` value with input, output, cached,
and reasoning token counts. The values in `metadata_json` are JSON strings.
Usage is `None` if the SDK or runtime is older than macOS 27.0.
Build with the `macos_26_0` feature and the macOS 27.0 SDK for these APIs.

## Structured generation

```rust,no_run
use foundation_models::prelude::*;

# fn main() -> Result<(), Box<dyn std::error::Error>> {
let schema = GenerationSchema::from_dynamic(
    DynamicGenerationSchema::object("Movie")
        .with_property(
            "title",
            DynamicGenerationProperty::new(DynamicGenerationSchema::string()),
        )
        .with_property(
            "year",
            DynamicGenerationProperty::new(DynamicGenerationSchema::integer()),
        ),
    [],
)?;

let session = LanguageModelSession::new()?;
let response = session.respond_generated(
    "Return JSON for one classic science-fiction movie.",
    &schema,
    true,
)?;
println!("{}", response.json_string()?);
# Ok(())
# }
```

## Coverage-oriented helpers

```rust,no_run
use foundation_models::prelude::*;

# fn main() -> Result<(), Box<dyn std::error::Error>> {
let schema = GenerationSchema::from_dynamic(
    DynamicGenerationSchema::array_of(DynamicGenerationSchema::string()).with_guides([
        GenerationGuide::minimum_count(1),
        GenerationGuide::maximum_count(3),
        GenerationGuide::element(GenerationGuide::string_pattern("^[a-z]+$")),
    ]),
    [],
)?;

let response_format = ResponseFormat::generating::<GeneratedContent>()?;
let tool = Tool::generable("echo", "Echo structured content", |args: GeneratedContent| {
    Ok(args.json_string()?)
})?;

println!("{}", schema.json_schema());
println!("{}", response_format.name());
println!("{}", tool.definition().name);
# Ok(())
# }
```

## Smoke example

```bash
cargo run --example 06_smoke --features macos_26_0
cargo run --example 07_schema_surface --features macos_26_0
```

## Notes

- Swift-only compile-time macros such as `@Generable` and `@Guide` are exposed as Rust runtime traits/builders (`Generable`, `GenerationGuide`, `DynamicGenerationSchema`).
- There is no BackgroundAssets integration: the former `backgroundassets` feature only re-exported the sibling crate, and its one SDK link, `SystemLanguageModel.Adapter.isCompatible(_ assetPack:)`, was deprecated in macOS 26.4 and removed in 27.0. Depend on `backgroundassets` directly.
- Text streams deliver `StreamEvent::Chunk` deltas cut from the full snapshot on UTF-8 boundaries, so concatenating them reproduces the reply even when a grapheme cluster grows across snapshots (ZWJ emoji, skin tones, combining marks). If the model rewrites text it already streamed, `StreamEvent::Replace` carries the whole new text.
- `GeneratedContent::generation_id()` returns the attached `GenerationId`. It owns the Swift `GenerationID` it names, which the bridge releases when the last clone is dropped; `best_effort_string()` and `Display` give its description. A `Refusal` taken from an error owns its Swift refusal the same way.
- Typed generation/schema/adapter error metadata plus refusal helpers are available through `FMError::{generation_error_context, adapter_asset_error_context, schema_error_context, recovery_suggestion, failure_reason, refusal, tool_call_error}`.
- The macOS 27.0 SDK does not expose standalone `PromptTag`, `Conversation`, `SystemPrompt`, `Examples`, `LanguageModelInputContent`, `LanguageModelOutputContent`, or `Streaming` symbols. See [`COVERAGE.md`](COVERAGE.md) for the audited matrix.

## License

Licensed under either of [Apache-2.0](LICENSE-APACHE) or [MIT](LICENSE-MIT) at your option.
