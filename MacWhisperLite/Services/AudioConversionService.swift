//
//  AudioConversionService.swift
//  MacWhisperLite
//
//  Created by ian kuo on 2026-12-22.
//


import Foundation

struct AudioConversionService {

    enum ConversionError: LocalizedError {
        case ffmpegNotFound
        case conversionFailed(String)

        var errorDescription: String? {
            switch self {
            case .ffmpegNotFound:
                return "FFmpeg was not found."

            case .conversionFailed(let message):
                return "Audio conversion failed: \(message)"
            }
        }
    }

    func convertOGGToWAV(inputURL: URL) async throws -> URL {

        try await Task.detached {

            let ffmpegPath = "/opt/homebrew/bin/ffmpeg"

            guard FileManager.default.fileExists(
                atPath: ffmpegPath
            ) else {
                throw ConversionError.ffmpegNotFound
            }

            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("wav")

            let process = Process()

            process.executableURL = URL(fileURLWithPath: ffmpegPath)

            process.arguments = [
                "-y",
                "-i", inputURL.path,
                "-vn",
                "-ac", "1",
                "-ar", "16000",
                "-c:a", "pcm_s16le",
                outputURL.path
            ]

            let errorPipe = Pipe()

            process.standardError = errorPipe
            process.standardOutput = Pipe()

            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {

                let errorData =
                    errorPipe.fileHandleForReading.readDataToEndOfFile()

                let errorMessage =
                    String(data: errorData, encoding: .utf8)
                    ?? "Unknown FFmpeg error"

                throw ConversionError.conversionFailed(errorMessage)
            }

            return outputURL

        }.value
    }
}
