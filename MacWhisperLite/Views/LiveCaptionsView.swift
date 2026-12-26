//
//  LiveCaptionsView.swift
//  MacWhisperLite
//
//  Created by ian kuo on 2026-07-14.
//


//
//  LiveCaptionsView.swift
//  MacWhisperLite
//
//  Created by ian kuo on 2026-07-14.
//

import SwiftUI
import SwiftData
import Translation

struct LiveCaptionsView: View {
    @ObservedObject var viewModel: TranscriptionViewModel
    @Environment(\.modelContext) private var modelContext

    //Keep TranslationSession Synced on Either Language Picker Change
    @State private var translationConfig: TranslationSession.Configuration?
    @State private var translatedConfirmed: String = ""

    private var displayedTranscript: String {
            let isEnToZhHant = viewModel.sourceLanguage == "en"
                && viewModel.targetLanguage == .traditionalChinese
            if isEnToZhHant && !translatedConfirmed.isEmpty {
                return translatedConfirmed
            }
            return viewModel.transcript
    }
    // Tracks the current detected microphone name for the UI label
    @State private var detectedMicName: String = "No Microphone"
    
    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Main Top Portion: Real-time Transcript Canvas
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 16) {
                        if viewModel.transcript.isEmpty {
                            Text("Click the microphone icon or start live recording to stream captions...")
                                .font(.title3)
                                .foregroundColor(.secondary)
                                .italic()
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 40)
                        } else {
                            Text(displayedTranscript)
                                .font(.system(.title2, design: .rounded))
                                .fontWeight(.medium)
                                .foregroundColor(.primary)
                                .lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id("BottomMarker") // Anchors autoscroll location
                        }
                    }
                    .padding(24)
                }
                // Scroll whenever either raw or translated caption text changes
                .onChange(of: displayedTranscript) { _, newText in
                    guard !newText.isEmpty else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("BottomMarker", anchor: .bottom)
                    }
                }
            }

            
            Divider()
            
            // MARK: - Bottom Utility Toolbar
            HStack(spacing: 16) {
                // Recording / Toggle Action Button
                Button {
                    viewModel.toggleLiveRecording(context: modelContext)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.isLiveRecording ? "stop.circle.fill" : "mic.circle.fill")
                            .foregroundColor(viewModel.isLiveRecording ? .red : .blue)
                            .font(.title3)
                        Text(viewModel.isLiveRecording ? "Stop Captions" : "Start Captions")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(viewModel.isLiveRecording ? Color.red.opacity(0.15) : Color.blue.opacity(0.15))
                .foregroundColor(viewModel.isLiveRecording ? .red : .blue)
                
                Spacer()
                // Add the Source & Target Language Pickers

                // Spoken (Source) Language Picker
                Menu {
                    Button {
                        viewModel.sourceLanguage = "zh"
                    } label: {
                        HStack {
                            Text("Chinese")
                            if viewModel.sourceLanguage == "zh" {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        viewModel.sourceLanguage = "en"
                    } label: {
                        HStack {
                            Text("English")
                            if viewModel.sourceLanguage == "en" {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "waveform")
                            .foregroundColor(.secondary)
                        Text(viewModel.sourceLanguage == "zh" ? "ZH" : "EN")
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Spoken audio language")

                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundColor(.secondary)

                // Output (Target) Language Picker
                Menu {
                    Button {
                        viewModel.targetLanguage = .traditionalChinese
                    } label: {
                        HStack {
                            Text("繁體中文 (Traditional)")
                            if viewModel.targetLanguage == .traditionalChinese {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        viewModel.targetLanguage = .english
                    } label: {
                        HStack {
                            Text("English")
                            if viewModel.targetLanguage == .english {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "captions.bubble")
                            .foregroundColor(.secondary)
                        Text(viewModel.targetLanguage == .traditionalChinese ? "繁中" : "EN")
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Caption output language")

                // Audio Source Selector Dropdown Button
                Menu {
                    Menu("Microphone") {
                        Button {
                            viewModel.selectedDevice = .microphone
                        } label: {
                            HStack {
                                Text(viewModel.activeMicrophoneName)
                                if viewModel.selectedDevice == .microphone {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    
                    Button {
                        // viewModel.selectedDevice = .systemAudio
                    } label: {
                        Text("All System Audio")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: viewModel.hasMicrophoneConnected ? "waveform.and.mic" : "mic.slash")
                            .foregroundColor(viewModel.hasMicrophoneConnected ? .primary : .red)
                        Text(viewModel.activeMicrophoneName)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                
                Divider()
                    .frame(height: 16)
                
                // Close Action (Closes app window wrapper on macOS)
                Button("Close") {
                    NSApplication.shared.keyWindow?.close()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .onAppear {
            refreshHardwareStatus()
            syncTranslationConfig()
        }
        .onChange(of: viewModel.sourceLanguage) { _, _ in
            syncTranslationConfig()
        }
        .onChange(of: viewModel.targetLanguage) { _, _ in
            syncTranslationConfig()
        }
        .onChange(of: viewModel.transcript) { _, _ in
            translationConfig?.invalidate()
        }
        .translationTask(translationConfig) { session in
            let sourceText = viewModel.transcript
            guard !sourceText.isEmpty else {
                translatedConfirmed = ""
                return
            }
            if let response = try? await session.translate(sourceText) {
                translatedConfirmed = response.targetText
                    .applyingTransform(StringTransform("Hans-Hant"), reverse: false)
                    ?? response.targetText
            }
        }

    }
    private func syncTranslationConfig() {
        if viewModel.sourceLanguage == "en" && viewModel.targetLanguage == .traditionalChinese {
            translationConfig = TranslationSession.Configuration(
                source: Locale.Language(identifier: "en"),
                target: Locale.Language(identifier: "zh-Hant")
            )
        } else {
            translationConfig = nil
            translatedConfirmed = ""
        }
    }

    /// Queries hardware layer to display the active device string
    private func refreshHardwareStatus() {
        let status = AudioDeviceDetector.checkAudioInputStatus()
        if status.hasInputDevice {
            self.detectedMicName = status.deviceName ?? "Default Microphone"
        } else {
            self.detectedMicName = "No Mic Detected"
        }
    }
}
