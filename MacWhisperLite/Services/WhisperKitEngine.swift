//
//  WhisperKitEngine.swift
//  MacWhisperLite
//

import Foundation
import WhisperKit

actor WhisperKitEngine: TranscriptionEngine {
    let name = "WhisperKit (Core ML)"
    let supportsNativeMicStreaming = true

    private var whisperKit: WhisperKit?
    private var currentModel: WhisperModel?
    private var streamer: AudioStreamTranscriber?

    /// Tracks download progress (0.0 to 1.0)
    @MainActor var downloadProgress: Double = 0.0

    // Loads from main bundle for offline use ~1.6GB memory
    func loadModel(_ model: WhisperModel) async throws {
        await stopNativeMicStream()

        let targetModelName = await model.modelName(for: .whisperKit)
        print("📦 Main Bundle Path:\n\(Bundle.main.bundlePath)")

        if let path = Bundle.main.path(forResource: "openai_whisper-large-v3-v20240930_626MB", ofType: nil) {
            print("✅ Successfully found model in Main Bundle at: \(path)")
        } else {
            print("❌ Model directory NOT found in Main Bundle root.")
        }

        // Locate model folder inside App Bundle
        guard let bundledFolderURL = Bundle.main.url(forResource: targetModelName, withExtension: nil) else {
            throw NSError(
                domain: "WhisperKitEngine",
                code: -404,
                userInfo: [NSLocalizedDescriptionKey: "Model folder '\(targetModelName)' not found in main bundle."]
            )
        }

        // Load WhisperKit context directly from local bundle URL
        let kit = try await WhisperKit(
            modelFolder: bundledFolderURL.path,
            download: false
        )

        guard kit.modelState == .loaded else {
            throw NSError(
                domain: "WhisperKitEngine",
                code: -1001,
                userInfo: [NSLocalizedDescriptionKey: "Failed to load bundled CoreML model."]
            )
        }

        self.whisperKit = kit
        self.currentModel = model
    }

    private func updateProgress(_ fraction: Double) {
        Task { @MainActor in
            self.downloadProgress = fraction
        }
    }

    func transcribe(audioURL: URL) async throws -> String {
        guard let pipe = whisperKit else { throw WhisperError.initializationFailed }
        let results = try await pipe.transcribe(audioPath: audioURL.path)
        return results
            .compactMap { $0.text }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func transcribe(pcmBuffer: [Float]) async throws -> String {
        guard let pipe = whisperKit else { throw WhisperError.initializationFailed }
        let results = try await pipe.transcribe(audioArray: pcmBuffer)
        return results
            .compactMap { $0.text }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func transcribeSegment(audioURL: URL, startTime: Double, duration: Double) async throws -> String {
        // Force model initialization if context is missing or un-loaded
        if whisperKit == nil || whisperKit?.modelState != .loaded {
            let activeModel = currentModel ?? .large
            try await loadModel(activeModel)
        }

        guard let kit = whisperKit, kit.modelState == .loaded else {
            throw NSError(
                domain: "WhisperKitEngine",
                code: -1002,
                userInfo: [NSLocalizedDescriptionKey: "File transcription error: Failed to initialize the Whisper context."]
            )
        }

        var options = DecodingOptions()

        // 1. Force task to transcribe (prevent English translation)
        options.task = .transcribe

        // 2. Enable automatic language detection with prefill prompt
        options.detectLanguage = true
        options.usePrefillPrompt = true

        // 3. Slice to the requested timestamp range
        options.clipTimestamps = [Float(startTime), Float(startTime + duration)]

        let results = try await kit.transcribe(audioPath: audioURL.path, decodeOptions: options)
        return results.first?.text ?? ""
    }

    // MARK: - Native Live Microphone Streaming
    func startNativeMicStream(
        sourceLanguage: String,
        targetLanguage: CaptionOutputLanguage,
        onUpdate: @escaping @Sendable (String) -> Void
    ) async throws {
        await stopNativeMicStream()

        if whisperKit == nil || whisperKit?.modelState != .loaded {
            let activeModel = currentModel ?? .tiny
            try await loadModel(activeModel)
        }

        guard let pipe = whisperKit, let tokenizer = pipe.tokenizer else {
            throw WhisperError.initializationFailed
        }

        let options = Self.makeDecodingOptions(
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            tokenizer: tokenizer
        )
        let shouldNormalizeTraditional =
            targetLanguage == .traditionalChinese && sourceLanguage == "zh"

        let newStreamer = AudioStreamTranscriber(
            audioEncoder: pipe.audioEncoder,
            featureExtractor: pipe.featureExtractor,
            segmentSeeker: pipe.segmentSeeker,
            textDecoder: pipe.textDecoder,
            tokenizer: tokenizer,
            audioProcessor: pipe.audioProcessor,
            decodingOptions: options
        ) { _, newState in
            var combined = (newState.confirmedSegments + newState.unconfirmedSegments)
                .map(\.text)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if shouldNormalizeTraditional {
                combined = Self.normalizeTraditionalChinese(combined)
            }

            onUpdate(combined)
        }

        self.streamer = newStreamer
        try await newStreamer.startStreamTranscription()
    }

    func stopNativeMicStream() async {
        await streamer?.stopStreamTranscription()
        streamer = nil
    }

    // MARK: - Decoding & Script Helpers
    nonisolated private static func makeDecodingOptions(
        sourceLanguage: String,
        targetLanguage: CaptionOutputLanguage,
        tokenizer: any WhisperTokenizer
    ) -> DecodingOptions {
        if targetLanguage == .english && sourceLanguage != "en" {
            return DecodingOptions(
                task: .translate,
                language: sourceLanguage,
                skipSpecialTokens: true
            )
        }

        if targetLanguage == .traditionalChinese && sourceLanguage == "zh" {
            let prompt = "以下是繁體中文的逐字稿，請使用繁體中文與標點符號。"
            let promptTokens = tokenizer.encode(text: prompt)
                .filter { $0 < tokenizer.specialTokens.specialTokenBegin }

            return DecodingOptions(
                task: .transcribe,
                language: "zh",
                skipSpecialTokens: true,
                promptTokens: promptTokens
            )
        }

        return DecodingOptions(
            task: .transcribe,
            language: sourceLanguage,
            skipSpecialTokens: true
        )
    }

    nonisolated private static func normalizeTraditionalChinese(_ text: String) -> String {
        text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
    }
}
