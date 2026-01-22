//
//  ContentView.swift
//  BPM Key Detector
//
//  Main application view
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var audioAnalyzer = AudioAnalyzer()
    @State private var selectedTab = 0

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HeaderView()

            Divider()

            // Tab Selector
            TabSelectorView(selectedTab: $selectedTab)

            Divider()

            // Main Content Area
            TabView(selection: $selectedTab) {
                FileAnalysisView(audioAnalyzer: audioAnalyzer)
                    .tag(0)

                BatchAnalysisView(audioAnalyzer: audioAnalyzer)
                    .tag(1)

                MicrophoneView(audioAnalyzer: audioAnalyzer)
                    .tag(2)
            }
            .tabViewStyle(.automatic)
        }
        .background(Color.white)
    }
}

// MARK: - Header View
struct HeaderView: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("BPM & Key Detector")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.black)

            Text("Analyze tempo and musical key from audio")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background(Color.white)
    }
}

// MARK: - Tab Selector View
struct TabSelectorView: View {
    @Binding var selectedTab: Int

    var body: some View {
        HStack(spacing: 0) {
            TabButton(title: "File", isSelected: selectedTab == 0) {
                selectedTab = 0
            }

            TabButton(title: "Batch", isSelected: selectedTab == 1) {
                selectedTab = 1
            }

            TabButton(title: "Microphone", isSelected: selectedTab == 2) {
                selectedTab = 2
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color(white: 0.95))
    }
}

struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? .black : .gray)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(isSelected ? Color.white : Color.clear)
                .cornerRadius(6)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - File Analysis View
struct FileAnalysisView: View {
    @ObservedObject var audioAnalyzer: AudioAnalyzer
    @State private var isDraggingOver = false
    @State private var showingFilePicker = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            // Content Area - Shows Drag & Drop, Loading, or Results
            ZStack {
                if audioAnalyzer.isAnalyzing {
                    // Loading State
                    LoadingView()
                } else if let result = audioAnalyzer.analysisResult {
                    // Results State
                    ResultsDisplayView(result: result, onClear: {
                        audioAnalyzer.analysisResult = nil
                    })
                } else {
                    // Drag and Drop Area
                    DragDropArea(
                        isDraggingOver: $isDraggingOver,
                        showingFilePicker: $showingFilePicker,
                        onDrop: handleDrop
                    )
                }
            }
            .padding(.horizontal, 40)
            .frame(height: 350)

            // Supported Formats (only show when idle)
            if !audioAnalyzer.isAnalyzing && audioAnalyzer.analysisResult == nil {
                Text("Supports: WAV, MP3, FLAC, AIFF, OGG, M4A")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
            }

            Spacer()
        }
        .padding(.vertical, 20)
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.audio, .mp3, .wav, .aiff],
            allowsMultipleSelection: false
        ) { result in
            handleFileSelection(result: result)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else {
                return
            }

            DispatchQueue.main.async {
                audioAnalyzer.analyzeFile(url: url)
            }
        }

        return true
    }

    private func handleFileSelection(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                audioAnalyzer.analyzeFile(url: url)
            }
        case .failure(let error):
            print("File selection error: \(error)")
        }
    }
}

// MARK: - Batch Analysis View
struct BatchAnalysisView: View {
    @ObservedObject var audioAnalyzer: AudioAnalyzer
    @State private var showingFilePicker = false
    @State private var batchResults: [BatchResult] = []
    @State private var isProcessing = false

    var body: some View {
        VStack(spacing: 20) {
            if batchResults.isEmpty {
                // Initial State
                Spacer()

                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 48))
                    .foregroundColor(.gray)

                Text("Select Multiple Files")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.black)

                Button("Choose Files") {
                    showingFilePicker = true
                }
                .buttonStyle(PrimaryButtonStyle())

                Text("Analyze multiple audio files at once")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)

                Spacer()
            } else {
                // Results Table
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Batch Results (\(batchResults.count) files)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 20)
                            .padding(.top, 10)

                        ForEach(batchResults) { result in
                            BatchResultRow(result: result)
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button("Clear Results") {
                        batchResults = []
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button("Add More Files") {
                        showingFilePicker = true
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button("Export CSV") {
                        exportResults()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.bottom, 20)
            }
        }
        .padding(.vertical, 20)
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.audio, .mp3, .wav, .aiff],
            allowsMultipleSelection: true
        ) { result in
            handleMultipleFiles(result: result)
        }
    }

    private func handleMultipleFiles(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            isProcessing = true
            processBatch(urls: urls)
        case .failure(let error):
            print("File selection error: \(error)")
        }
    }

    private func processBatch(urls: [URL]) {
        for url in urls {
            guard url.startAccessingSecurityScopedResource() else { continue }
            defer { url.stopAccessingSecurityScopedResource() }

            // Analyze file synchronously for batch
            DispatchQueue.global(qos: .userInitiated).async {
                let result = audioAnalyzer.analyzeFileSync(url: url)
                if let result = result {
                    let batchResult = BatchResult(
                        filename: url.lastPathComponent,
                        bpm: result.bpm,
                        key: result.keyString,
                        bpmConfidence: result.bpmConfidence,
                        keyConfidence: result.keyConfidence
                    )

                    DispatchQueue.main.async {
                        batchResults.append(batchResult)
                    }
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            isProcessing = false
        }
    }

    private func exportResults() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "batch_results.csv"
        panel.allowedContentTypes = [.commaSeparatedText]

        panel.begin { response in
            if response == .OK, let url = panel.url {
                saveCSV(to: url)
            }
        }
    }

    private func saveCSV(to url: URL) {
        var csvText = "Filename,BPM,Key,BPM Confidence,Key Confidence\n"

        for result in batchResults {
            let line = "\(result.filename),\(result.bpm),\(result.key),\(result.bpmConfidence),\(result.keyConfidence)\n"
            csvText.append(line)
        }

        do {
            try csvText.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            print("Failed to save CSV: \(error)")
        }
    }
}

struct BatchResult: Identifiable {
    let id = UUID()
    let filename: String
    let bpm: Double
    let key: String
    let bpmConfidence: String
    let keyConfidence: String
}

struct BatchResultRow: View {
    let result: BatchResult

    var body: some View {
        HStack {
            Text(result.filename)
                .font(.system(size: 12))
                .foregroundColor(.black)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(String(format: "%.1f", result.bpm))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.black)
                .frame(width: 50)

            Text(result.key)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.black)
                .frame(width: 80)

            ConfidenceBadge(level: result.bpmConfidence)
            ConfidenceBadge(level: result.keyConfidence)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(Color(white: 0.98))
    }
}

// MARK: - Microphone View
struct MicrophoneView: View {
    @ObservedObject var audioAnalyzer: AudioAnalyzer
    @State private var duration: Double = 10.0

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            // Content Area - Shows Recording UI, Loading, or Results
            ZStack {
                if audioAnalyzer.isAnalyzing || audioAnalyzer.isRecording {
                    // Recording/Loading State
                    RecordingView(
                        isRecording: audioAnalyzer.isRecording,
                        recordingTime: audioAnalyzer.recordingTime
                    )
                } else if let result = audioAnalyzer.analysisResult {
                    // Results State
                    ResultsDisplayView(result: result, onClear: {
                        audioAnalyzer.analysisResult = nil
                        audioAnalyzer.errorMessage = nil
                    })
                } else {
                    // Idle State - Recording UI
                    MicrophoneIdleView(
                        duration: $duration,
                        onStartRecording: {
                            audioAnalyzer.startRecording(duration: duration)
                        },
                        errorMessage: audioAnalyzer.errorMessage
                    )
                }
            }
            .padding(.horizontal, 40)
            .frame(height: 350)

            Spacer()
        }
        .padding(.vertical, 20)
    }
}

// MARK: - Microphone Idle View
struct MicrophoneIdleView: View {
    @Binding var duration: Double
    let onStartRecording: () -> Void
    let errorMessage: String?

    var body: some View {
        VStack(spacing: 30) {
            // Microphone Icon
            Image(systemName: "mic")
                .font(.system(size: 64))
                .foregroundColor(.gray)

            // Duration Slider
            VStack(spacing: 8) {
                Text("Recording Duration: \(Int(duration)) seconds")
                    .font(.system(size: 14))
                    .foregroundColor(.black)

                Slider(value: $duration, in: 5...60, step: 5)
                    .frame(width: 300)
            }

            // Record Button
            Button("Start Recording") {
                onStartRecording()
            }
            .buttonStyle(PrimaryButtonStyle())

            // Error Message
            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
    }
}

// MARK: - Recording View
struct RecordingView: View {
    let isRecording: Bool
    let recordingTime: Double

    var body: some View {
        VStack(spacing: 20) {
            // Animated Microphone Icon
            Image(systemName: "mic.fill")
                .font(.system(size: 64))
                .foregroundColor(.black)

            if isRecording {
                Text("Recording...")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.black)

                Text(String(format: "%.1f seconds", recordingTime))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.black)

                Text("Please wait while recording completes")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            } else {
                // Analyzing after recording
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    .scaleEffect(1.5)
                    .padding(.top, 10)

                Text("Analyzing Recording...")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.black)
                    .padding(.top, 10)

                Text("This may take a few seconds")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Results View
struct ResultsView: View {
    let result: AnalysisResult

    var body: some View {
        VStack(spacing: 16) {
            Text("Analysis Results")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.black)

            HStack(spacing: 40) {
                // BPM Result
                VStack(spacing: 8) {
                    Text("BPM")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)

                    Text(String(format: "%.1f", result.bpm))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.black)

                    ConfidenceBadge(level: result.bpmConfidence)
                }

                Divider()
                    .frame(height: 80)

                // Key Result
                VStack(spacing: 8) {
                    Text("Key")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)

                    Text(result.keyString)
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.black)

                    ConfidenceBadge(level: result.keyConfidence)
                }
            }

            if let filename = result.filename {
                Text(filename)
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.98))
    }
}


// MARK: - Analyzing View
struct AnalyzingView: View {
    @State private var rotation: Double = 0

    var body: some View {
        VStack(spacing: 16) {
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(Color.black, lineWidth: 3)
                .frame(width: 40, height: 40)
                .rotationEffect(.degrees(rotation))
                .onAppear {
                    withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) {
                        rotation = 360
                    }
                }

            Text("Analyzing...")
                .font(.system(size: 14))
                .foregroundColor(.black)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.98))
    }
}

// MARK: - Placeholder View
struct PlaceholderView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 32))
                .foregroundColor(.gray.opacity(0.5))

            Text("Select a file or record to analyze")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.98))
    }
}

// MARK: - Drag & Drop Area Component
struct DragDropArea: View {
    @Binding var isDraggingOver: Bool
    @Binding var showingFilePicker: Bool
    let onDrop: ([NSItemProvider]) -> Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 2, dash: [8])
                )
                .foregroundColor(isDraggingOver ? .black : .gray)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isDraggingOver ? Color.black.opacity(0.05) : Color.clear)
                )

            VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 48))
                    .foregroundColor(.gray)

                Text("Drag & Drop Audio File")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.black)

                Text("or")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)

                Button("Choose File") {
                    showingFilePicker = true
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDraggingOver) { providers in
            onDrop(providers)
        }
    }
}

// MARK: - Loading View Component
struct LoadingView: View {
    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                .scaleEffect(1.5)

            Text("Analyzing Audio...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.black)

            Text("This may take a few seconds")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Results Display View Component
struct ResultsDisplayView: View {
    let result: AnalysisResult
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            // Title
            Text("Analysis Results")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.black)

            // Results Grid
            HStack(spacing: 40) {
                // BPM
                VStack(spacing: 12) {
                    Text("BPM")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)

                    Text(String(format: "%.1f", result.bpm))
                        .font(.system(size: 48, weight: .bold))
                        .foregroundColor(.black)

                    ConfidenceBadge(level: result.bpmConfidence)
                }

                // Key
                VStack(spacing: 12) {
                    Text("Key")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)

                    Text(result.keyString)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.black)

                    ConfidenceBadge(level: result.keyConfidence)
                }
            }
            .padding(.vertical, 20)

            // Analyze Another Button
            Button("Analyze Another File") {
                onClear()
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.98))
        .cornerRadius(12)
    }
}

// MARK: - Confidence Badge
struct ConfidenceBadge: View {
    let level: String

    var badgeColor: Color {
        switch level.lowercased() {
        case "high": return Color.green.opacity(0.2)
        case "medium": return Color.orange.opacity(0.2)
        default: return Color.gray.opacity(0.2)
        }
    }

    var textColor: Color {
        switch level.lowercased() {
        case "high": return Color.green
        case "medium": return Color.orange
        default: return Color.gray
        }
    }

    var body: some View {
        Text(level)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(textColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(badgeColor)
            .cornerRadius(12)
    }
}

// MARK: - Button Styles
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(configuration.isPressed ? Color.gray : Color.black)
            .cornerRadius(8)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(Color.white)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

#Preview {
    ContentView()
        .frame(width: 600, height: 500)
}
