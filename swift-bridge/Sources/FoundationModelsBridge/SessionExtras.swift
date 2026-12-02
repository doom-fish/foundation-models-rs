import Foundation

#if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
import FoundationModels
#endif

#if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
@available(macOS 26.0, *)
func feedbackSentiment(from rawValue: String?) -> LanguageModelFeedback.Sentiment? {
    switch rawValue {
    case nil:
        return nil
    case "positive":
        return .positive
    case "negative":
        return .negative
    default:
        return .neutral
    }
}

@available(macOS 26.0, *)
func feedbackIssueCategory(from rawValue: String) -> LanguageModelFeedback.Issue.Category {
    switch rawValue {
    case "too_verbose":
        return .tooVerbose
    case "did_not_follow_instructions":
        return .didNotFollowInstructions
    case "incorrect":
        return .incorrect
    case "stereotype_or_bias":
        return .stereotypeOrBias
    case "suggestive_or_sexual":
        return .suggestiveOrSexual
    case "vulgar_or_offensive":
        return .vulgarOrOffensive
    case "triggered_guardrail_unexpectedly":
        return .triggeredGuardrailUnexpectedly
    default:
        return .unhelpful
    }
}

@available(macOS 26.0, *)
struct PreparedResponseRequest: Sendable {
    let prompt: Prompt
    let options: GenerationOptions
    let schema: GenerationSchema?
    let includeSchemaInPrompt: Bool

    init(json: String) throws {
        let request = try decodeBridge(json, as: BridgeResponseRequest.self)
        prompt = try buildPrompt(from: request.prompt)
        options = try buildOptions(from: request.options)
        schema = try request.schemaJSON.map { try decodeGenerationSchema(from: $0) }
        includeSchemaInPrompt = request.includeSchemaInPrompt ?? true
    }
}
#endif

@_cdecl("fm_session_create_ex")
public func fm_session_create_ex(
    _ modelPtr: UnsafeMutableRawPointer?,
    _ instructionsJSON: UnsafePointer<CChar>?,
    _ transcriptJSON: UnsafePointer<CChar>?,
    _ toolsJSON: UnsafePointer<CChar>?,
    _ toolContext: UnsafeMutableRawPointer?,
    _ toolContextRelease: (@convention(c) (UnsafeMutableRawPointer?) -> Void)?,
    _ toolCallback: (@convention(c) (
        UnsafeMutableRawPointer?,
        UnsafePointer<CChar>?,
        UnsafePointer<CChar>?,
        UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
        UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
    ) -> Int32)?,
    _ errorOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> UnsafeMutableRawPointer? {
    let toolOwner = toolContext.flatMap { pointer in
        toolContextRelease.map { RustToolContext(pointer: pointer, release: $0) }
    }
    #if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
    if #available(macOS 26.0, *) {
        do {
            let model = systemModel(from: modelPtr)
            let tools = try buildTools(
                specsJSON: toolsJSON.map { String(cString: $0) },
                owner: toolOwner,
                callback: toolCallback
            )
            let session: LanguageModelSession
            if let transcriptJSON {
                let transcript = try decodeTranscript(from: String(cString: transcriptJSON))
                session = LanguageModelSession(model: model, tools: tools, transcript: transcript)
            } else if let instructionsJSON {
                let instructionsBridge = try decodeBridge(String(cString: instructionsJSON), as: BridgeInstructions.self)
                let instructions = try buildInstructions(from: instructionsBridge)
                session = LanguageModelSession(model: model, tools: tools, instructions: instructions)
            } else {
                session = LanguageModelSession(model: model, tools: tools, instructions: nil)
            }
            return Unmanaged.passRetained(SessionBox(session)).toOpaque()
        } catch {
            writeErrorOut(errorOut, error.localizedDescription)
            return nil
        }
    }
    #endif
    _ = toolOwner
    writeErrorOut(errorOut, "FoundationModels requires macOS 26.0 or newer")
    return nil
}

@_cdecl("fm_session_prewarm_prompt_json")
public func fm_session_prewarm_prompt_json(
    _ sessionPtr: UnsafeMutableRawPointer,
    _ promptJSON: UnsafePointer<CChar>?,
    _ errorOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> Int32 {
    #if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
    if #available(macOS 26.0, *) {
        do {
            let prompt = try promptJSON.map { try buildPrompt(from: decodeBridge(String(cString: $0), as: BridgePrompt.self)) }
            sessionBox(from: sessionPtr).session.prewarm(promptPrefix: prompt)
            return FM_OK
        } catch {
            let (code, message) = mapError(error)
            writeErrorOut(errorOut, message)
            return code
        }
    }
    #endif
    writeErrorOut(errorOut, "FoundationModels requires macOS 26.0 or newer")
    return FM_MODEL_UNAVAILABLE
}

@_cdecl("fm_session_respond_request_json")
public func fm_session_respond_request_json(
    _ sessionPtr: UnsafeMutableRawPointer,
    _ requestJSON: UnsafePointer<CChar>,
    _ context: UnsafeMutableRawPointer?,
    _ callback: @convention(c) (
        UnsafeMutableRawPointer?,
        UnsafeMutablePointer<CChar>?,
        UnsafeMutablePointer<CChar>?,
        Int32
    ) -> Void
) -> UnsafeMutableRawPointer? {
    #if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
    if #available(macOS 26.0, *) {
        let box = sessionBox(from: sessionPtr)
        let request: PreparedResponseRequest
        do {
            request = try PreparedResponseRequest(json: String(cString: requestJSON))
        } catch {
            let (code, message) = mapError(error)
            callback(context, nil, ffiString(message), code)
            return nil
        }
        return startBridgeTask(gate: box.gate) {
            let lease = BridgeLease()
            defer { lease.end() }
            do {
                try Task.checkCancellation()
                if let schema = request.schema {
                    let response = try await box.session.respond(
                        to: request.prompt,
                        schema: schema,
                        includeSchemaInPrompt: request.includeSchemaInPrompt,
                        options: request.options
                    )
                    let transcriptJSON = try encodeTranscriptJSON(entries: response.transcriptEntries)
                    let payload = BridgeStructuredResponse(
                        content: bridgeGeneratedContent(response.content, lease: lease),
                        rawContent: bridgeGeneratedContent(response.rawContent, lease: lease),
                        transcriptJSON: transcriptJSON
                    )
                    callback(context, ffiString(try encodeBridge(payload)), nil, FM_OK)
                } else {
                    let response = try await box.session.respond(to: request.prompt, options: request.options)
                    let transcriptJSON = try encodeTranscriptJSON(entries: response.transcriptEntries)
                    let payload = BridgeTextResponse(
                        content: response.content,
                        rawContent: bridgeGeneratedContent(response.rawContent, lease: lease),
                        transcriptJSON: transcriptJSON
                    )
                    callback(context, ffiString(try encodeBridge(payload)), nil, FM_OK)
                }
            } catch {
                let (code, message) = mapError(error, lease: lease)
                callback(context, nil, ffiString(message), code)
            }
        }
    }
    #endif
    callback(context, nil, ffiString("FoundationModels requires macOS 26.0 or newer"), FM_MODEL_UNAVAILABLE)
    return nil
}

@_cdecl("fm_session_stream_request_json")
public func fm_session_stream_request_json(
    _ sessionPtr: UnsafeMutableRawPointer,
    _ requestJSON: UnsafePointer<CChar>,
    _ context: UnsafeMutableRawPointer?,
    _ callback: @convention(c) (
        UnsafeMutableRawPointer?,
        UnsafeMutablePointer<CChar>?,
        Bool,
        Int32
    ) -> Void
) -> UnsafeMutableRawPointer? {
    #if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
    if #available(macOS 26.0, *) {
        let box = sessionBox(from: sessionPtr)
        let request: PreparedResponseRequest
        do {
            request = try PreparedResponseRequest(json: String(cString: requestJSON))
        } catch {
            let (code, message) = mapError(error)
            callback(context, ffiString(message), true, code)
            return nil
        }
        return startBridgeTask(gate: box.gate) {
            do {
                try Task.checkCancellation()
                let entriesBefore = box.session.transcript.count
                if let schema = request.schema {
                    let stream = box.session.streamResponse(
                        to: request.prompt,
                        schema: schema,
                        includeSchemaInPrompt: request.includeSchemaInPrompt,
                        options: request.options
                    )
                    let cancelled: Bool
                    do {
                        for try await snapshot in stream {
                            let payload = BridgeStructuredStreamSnapshot(
                                content: BridgeGeneratedContent(json: snapshot.content.jsonString, generationID: nil),
                                rawContent: BridgeGeneratedContent(json: snapshot.rawContent.jsonString, generationID: nil),
                                isComplete: snapshot.content.isComplete,
                                usage: bridgeStreamUsage(from: snapshot)
                            )
                            callback(context, ffiString(try encodeBridge(payload)), false, FM_OK)
                        }
                        cancelled = Task.isCancelled
                        finishStream(cancelled: cancelled, context: context, callback: callback)
                    } catch {
                        cancelled = error is CancellationError || Task.isCancelled
                        let lease = BridgeLease()
                        defer { lease.end() }
                        let (code, message) = mapError(error, lease: lease)
                        callback(context, ffiString(message), true, code)
                    }
                    if cancelled {
                        await settleCancelledStream(box.session, entriesBefore: entriesBefore)
                    }
                } else {
                    let cancelled = await streamTextResponse(
                        box.session.streamResponse(to: request.prompt, options: request.options),
                        context: context,
                        callback: callback
                    )
                    if cancelled {
                        await settleCancelledStream(box.session, entriesBefore: entriesBefore)
                    }
                }
            } catch {
                let (code, message) = mapError(error)
                callback(context, ffiString(message), true, code)
            }
        }
    }
    #endif
    callback(context, ffiString("FoundationModels requires macOS 26.0 or newer"), true, FM_MODEL_UNAVAILABLE)
    return nil
}

@_cdecl("fm_session_log_feedback_attachment_json")
public func fm_session_log_feedback_attachment_json(
    _ sessionPtr: UnsafeMutableRawPointer,
    _ requestJSON: UnsafePointer<CChar>,
    _ lengthOut: UnsafeMutablePointer<Int>?,
    _ errorOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> UnsafeMutableRawPointer? {
    #if canImport(FoundationModels) && FOUNDATION_MODELS_HAS_MACOS26_SDK
    if #available(macOS 26.0, *) {
        do {
            let session = sessionBox(from: sessionPtr).session
            let request = try decodeBridge(String(cString: requestJSON), as: BridgeFeedbackRequest.self)
            let issues = request.issues.map {
                LanguageModelFeedback.Issue(
                    category: feedbackIssueCategory(from: $0.category),
                    explanation: $0.explanation
                )
            }
            let sentiment = feedbackSentiment(from: request.sentiment)
            let data: Data
            if let desiredOutputTranscriptJSON = request.desiredOutputTranscriptJSON {
                data = session.logFeedbackAttachment(
                    sentiment: sentiment,
                    issues: issues,
                    desiredOutput: try firstTranscriptEntry(from: desiredOutputTranscriptJSON)
                )
            } else if let desiredResponseText = request.desiredResponseText {
                data = session.logFeedbackAttachment(
                    sentiment: sentiment,
                    issues: issues,
                    desiredResponseText: desiredResponseText
                )
            } else if let desiredResponseContent = request.desiredResponseContent {
                data = session.logFeedbackAttachment(
                    sentiment: sentiment,
                    issues: issues,
                    desiredResponseContent: try buildGeneratedContent(from: desiredResponseContent)
                )
            } else {
                data = session.logFeedbackAttachment(
                    sentiment: sentiment,
                    issues: issues,
                    desiredOutput: nil
                )
            }
            lengthOut?.pointee = data.count
            return copyDataToHeap(data)
        } catch {
            writeErrorOut(errorOut, error.localizedDescription)
            return nil
        }
    }
    #endif
    writeErrorOut(errorOut, "FoundationModels requires macOS 26.0 or newer")
    return nil
}
