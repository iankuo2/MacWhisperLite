//
//  TranscriptionEngine.swift
//  MacWhisperLite
//

import Foundation

enum CaptionOutputLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case traditionalChinese = "zh-Hant"
}

/// Universal interface for any transcription backend (whisper.cpp, WhisperKit, API, etc.)
protocol TranscriptionEngine: Actor {
    /// Identifies the engine backend type for display or telemetry
    var name: String { get }

    /// Prepares/loads the specified model variant in memory
    func loadModel(_ model: WhisperModel) async throws

    /// Transcribes a full audio file given its URL
    func transcribe(audioURL: URL) async throws -> String

    /// Transcribes a raw 16kHz float PCM buffer (used for live streaming/captions)
    func transcribe(pcmBuffer: [Float]) async throws -> String

    /// Transcribes a specific slice of an audio file (used for timed SRT exports)
    func transcribeSegment(
        audioURL: URL,
        startTime: TimeInterval,
        duration: TimeInterval
    ) async throws -> String

    /// Returns true if this backend manages its own microphone capture & streaming
    var supportsNativeMicStreaming: Bool { get }

    /// Starts live microphone streaming with source/target language settings
    func startNativeMicStream(
        sourceLanguage: String,
        targetLanguage: CaptionOutputLanguage,
        onUpdate: @escaping @Sendable (String) -> Void
    ) async throws

    /// Stops any active native microphone stream
    func stopNativeMicStream() async
}

extension TranscriptionEngine {
    var supportsNativeMicStreaming: Bool { false }

    func startNativeMicStream(
        sourceLanguage: String,
        targetLanguage: CaptionOutputLanguage,
        onUpdate: @escaping @Sendable (String) -> Void
    ) async throws {}

    func stopNativeMicStream() async {}
}
