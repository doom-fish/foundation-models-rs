# FoundationModels SDK coverage

The baseline audit uses the macOS 26.5 SDK. The matrix also lists bindings that
require the macOS 27.0 SDK and runtime.

- `System/Library/Frameworks/FoundationModels.framework/Versions/A/Modules/FoundationModels.swiftmodule/arm64e-apple-macos.swiftinterface`
- Rust surface under `src/`
- Swift bridge under `swift-bridge/Sources/FoundationModelsBridge/`

## Requested surface matrix

| SDK symbol / area | Status | Rust / bridge coverage | Notes |
| --- | --- | --- | --- |
| `LanguageModelSession` | ✅ implemented | `src/session/mod.rs`, `swift-bridge/Sources/FoundationModelsBridge/FoundationModels.swift`, `SessionExtras.swift` | Covers session construction, transcript restore/export, `respond`, structured generation, streaming, tool calling, feedback attachments, `prewarm(promptPrefix:)`, and `isResponding`. |
| `SystemLanguageModel` | ✅ implemented | `src/model/mod.rs`, `swift-bridge/Sources/FoundationModelsBridge/ModelBridge.swift` | Covers availability, use cases, guardrails, configured handles, locale support, adapters, `contextSize`, async `tokenCount(for:)` for prompts, instructions, tools, schemas and transcripts (macOS 26.4+), and async adapter compilation. Guardrails are per model; the SDK has no session-level `guardrails:` parameter. |
| `Tool` | ✅ implemented | `src/tool.rs`, `swift-bridge/Sources/FoundationModelsBridge/ToolsBridge.swift` | Rust exposes dynamic tools plus schema-inferred `Tool::generable`; Swift bridge materializes them as FoundationModels `Tool`s. |
| `ToolCall` | ✅ implemented | `src/transcript.rs` | Covered as `foundation_models::ToolCall` / `Transcript::ToolCalls`. |
| `Transcript` | ✅ implemented | `src/transcript.rs`, `swift-bridge/Sources/FoundationModelsBridge/BridgeJSON.swift` | Covers transcript round-tripping, typed entries, collection helpers, and session restoration. |
| `TranscriptEntry` | ✅ implemented | `src/transcript.rs` | Re-exported as `TranscriptEntry` (`Entry` enum) with typed variants and `id()` helper. |
| `GenerationOptions` | ✅ implemented | `src/generation/mod.rs`, `swift-bridge/Sources/FoundationModelsBridge/FoundationModels.swift`, `BridgeJSON.swift` | Covers temperature, max tokens, greedy / top-k / top-p sampling, and deterministic seeds. `GenerationOptions::with_tool_calling_mode` sets `toolCallingMode` on macOS 27.0. |
| `GenerationSchema` | ✅ implemented | `src/schema.rs`, `swift-bridge/Sources/FoundationModelsBridge/SchemaBridge.swift` | Covers validated schemas, dynamic schemas, typed property schemas, explicit nil representation, `.null`, string-choice unions, and Swift-backed compilation. |
| `GenerationGuide` | ✅ implemented | `src/schema.rs`, `swift-bridge/Sources/FoundationModelsBridge/SchemaBridge.swift` | Covers string / numeric / decimal guides plus array count / element guides. |
| `Generable` | ✅ implemented | `src/schema.rs`, `src/content.rs` | Rust trait mirrors the SDK protocol and covers primitives, arrays, options, and `GeneratedContent`. |
| `Instructions` | ✅ implemented | `src/prompt.rs`, `swift-bridge/Sources/FoundationModelsBridge/BridgeJSON.swift` | Covers text + structured instructions and system-instructions session builders. |
| `Prompt` | ✅ implemented | `src/prompt.rs`, `swift-bridge/Sources/FoundationModelsBridge/BridgeJSON.swift` | Covers text + structured prompts, response requests, and prewarm prompt prefixes. |
| `PromptTag` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`. |
| `LanguageModelInputContent` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`. |
| `LanguageModelOutputContent` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`. |
| `ResponseFormat` | ✅ implemented | `src/prompt.rs`, `src/transcript.rs` | Covers schema-backed response formats plus `ResponseFormat::generating`. |
| `Conversation` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`; transcript/session history is represented by `Transcript`. |
| `ToolDefinition` | ✅ implemented | `src/prompt.rs`, `src/tool.rs`, `src/transcript.rs` | Covers explicit definitions plus conversion from `Tool` / `ToolSpec`. |
| `GenerationOptions.ToolCallingMode` | ✅ implemented | `src/generation/mod.rs`, `swift-bridge/Sources/FoundationModelsBridge/BridgeJSON.swift` | `ToolCallingMode` exposes `Allowed`, `Required`, and `Disallowed` on macOS 27.0. |
| `SystemPrompt` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`; system prompting is represented by `Instructions`. |
| `Examples` | ⏭️ skipped | n/a | No standalone public symbol in the macOS 26.5 `FoundationModels.swiftinterface`. |
| `Streaming` | ✅ implemented | `src/session/mod.rs` | Covered by `stream`, `stream_prompt`, `stream_generated`, `StreamEvent`, and `StructuredStreamEvent`. The SDK does not expose a standalone `Streaming` type. Streaming is synchronous (callback based); there is no async stream API yet. |

## Additional audited SDK items

| SDK symbol | Status | Notes |
| --- | --- | --- |
| `PromptBuilder` / `InstructionsBuilder` | ⏭️ skipped | Swift-only function-builder syntax; Rust uses `Prompt`, `Instructions`, `ToPrompt`, and `ToInstructions`. |
| `@Generable` / `@Guide` macros | ⏭️ skipped | Swift compile-time macros; Rust exposes runtime `Generable`, `GenerationGuide`, and `DynamicGenerationSchema` builders instead. |
| `Foundation.Decimal` | ✅ implemented | Exposed as a string-backed `Decimal` with `Generable`, `FromGeneratedContent`, and `ToGeneratedContent` support. |
| `LanguageModelSession.GenerationError.Context / Refusal / recoverySuggestion / failureReason` | ✅ implemented | Exposed via `GenerationErrorContext`, `Refusal`, and `FMError::{generation_error_context, recovery_suggestion, failure_reason, refusal}`. |
| `LanguageModelSession.ToolCallError.tool / underlyingError` | ✅ implemented | Exposed via `ToolCallError` and `FMError::tool_call_error()`. |
| `GenerationSchema.SchemaError.Context / recoverySuggestion` | ✅ implemented | Exposed via `SchemaErrorContext` and `FMError::{schema_error_context, recovery_suggestion}`. |
| `BackgroundAssets` companion integration | ❌ not provided | There is no BackgroundAssets interop in this crate; the former `backgroundassets` Cargo feature, which only re-exported the sibling crate, is removed. Depend on `backgroundassets` directly. The only SDK link, `SystemLanguageModel.Adapter.isCompatible(_ assetPack:)`, was deprecated in 26.4, is internal in the 26.5 interface and is gone from 27.0. |
| `SystemLanguageModel.Adapter.AssetError.Context / recoverySuggestion` | ✅ implemented | Exposed via `AdapterAssetErrorContext` and `FMError::{adapter_asset_error_context, recovery_suggestion}`. |
| `GenerationID` | ✅ implemented | Exposed as `GenerationId`, an owned handle to the Swift value that is released when its last clone drops; `GeneratedContent::{generation_id, with_generation_id}` preserve opaque IDs across the bridge. |
| `LanguageModelSession.ResponseStream.Snapshot.usage` | ✅ implemented | `StreamSnapshot::usage` reports token counts and metadata for both text and structured snapshots on macOS 27.0. |

## Not covered

- Other macOS 27.0 SDK additions include `PrivateCloudComputeLanguageModel`, `LanguageModelError`, `ImageAttachment`, `ReasoningLevel`, and `LanguageModelExecutor`. The crate does not wrap them.

## Verification

- `cargo test`
- `cargo test --features macos_26_0`
- `cargo clippy --all-features --all-targets -- -D warnings`
- `for ex in 01_hello 02_streaming 03_instructions 04_options 05_async 06_smoke 07_schema_surface; do cargo run --example "$ex" --features "macos_26_0 async"; done`
