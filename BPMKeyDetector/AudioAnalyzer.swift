//
//  AudioAnalyzer.swift
//  BPM Key Detector
//
//  Audio analysis coordinator that interfaces with Python backend
//

import Foundation
import Combine
import AVFoundation

// MARK: - Analysis Result Model
struct AnalysisResult: Codable {
    let bpm: Double
    let bpmConfidence: String
    let key: String
    let mode: String
    let keyString: String
    let keyConfidence: String
    let filename: String?
    let duration: Double?

    enum CodingKeys: String, CodingKey {
        case bpm
        case bpmConfidence = "bpm_confidence_level"
        case key
        case mode
        case keyString = "key_string"
        case keyConfidence = "key_confidence_level"
        case filename = "file"
        case duration
    }
}

// MARK: - Audio Analyzer
class AudioAnalyzer: ObservableObject {
    @Published var analysisResult: AnalysisResult?
    @Published var isAnalyzing = false
    @Published var isRecording = false
    @Published var recordingTime: Double = 0
    @Published var errorMessage: String?

    private var recordingTimer: Timer?
    private var recordingStartTime: Date?

    // Path to Python CLI analyzer
    private let pythonExecutable: String
    private let analyzerScript: String

    init() {
        // Find the Python executable and analyzer script
        // Sandboxing is disabled for development, so we can use home directory
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser.path
        let projectPath = "\(homeDirectory)/Documents/Codes/bpm-key-detector"

        // Use local python-backend directory bundled with Stage 2
        self.pythonExecutable = "\(projectPath)/stage2-gui/python-backend/venv/bin/python3"
        self.analyzerScript = "\(projectPath)/stage2-gui/python-backend/analyzer.py"

        print("Python path: \(pythonExecutable)")
        print("Analyzer script: \(analyzerScript)")

        // Verify paths exist
        if !FileManager.default.fileExists(atPath: pythonExecutable) {
            print("WARNING: Python executable not found at \(pythonExecutable)")
        }
        if !FileManager.default.fileExists(atPath: analyzerScript) {
            print("WARNING: Analyzer script not found at \(analyzerScript)")
        }
    }

    // MARK: - File Analysis
    func analyzeFile(url: URL) {
        guard !isAnalyzing else { return }

        isAnalyzing = true
        analysisResult = nil
        errorMessage = nil

        // Ensure we have access to the file
        guard url.startAccessingSecurityScopedResource() else {
            handleError("Unable to access file")
            return
        }

        defer {
            url.stopAccessingSecurityScopedResource()
        }

        // Run Python analyzer
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            let result = self.runPythonAnalyzer(arguments: ["--file", url.path])

            DispatchQueue.main.async {
                self.isAnalyzing = false

                if let result = result {
                    self.analysisResult = result
                } else {
                    self.handleError("Analysis failed. Please check the audio file format.")
                }
            }
        }
    }

    // Synchronous version for batch processing
    func analyzeFileSync(url: URL) -> AnalysisResult? {
        return runPythonAnalyzer(arguments: ["--file", url.path])
    }

    // MARK: - Microphone Recording
    func startRecording(duration: Double) {
        guard !isAnalyzing && !isRecording else { return }

        // Check and request microphone permission
        checkMicrophonePermission { [weak self] granted in
            guard let self = self else { return }

            if !granted {
                DispatchQueue.main.async {
                    self.handleError("Microphone access denied. Please grant permission in System Settings → Privacy & Security → Microphone")
                }
                return
            }

            // Permission granted, start recording
            DispatchQueue.main.async {
                self.beginRecording(duration: duration)
            }
        }
    }

    private func checkMicrophonePermission(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            // Already authorized
            completion(true)

        case .notDetermined:
            // Request permission
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                completion(granted)
            }

        case .denied, .restricted:
            // Permission denied or restricted
            completion(false)

        @unknown default:
            completion(false)
        }
    }

    private func beginRecording(duration: Double) {
        isRecording = true
        isAnalyzing = true
        analysisResult = nil
        errorMessage = nil
        recordingTime = 0
        recordingStartTime = Date()

        // Start recording timer
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, let startTime = self.recordingStartTime else { return }
            self.recordingTime = Date().timeIntervalSince(startTime)
        }

        // Run Python analyzer with microphone input
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            let result = self.runPythonAnalyzer(arguments: ["--mic", "--duration", String(Int(duration))])

            DispatchQueue.main.async {
                self.stopRecordingTimer()
                self.isRecording = false
                self.isAnalyzing = false

                if let result = result {
                    self.analysisResult = result
                } else {
                    self.handleError("Recording failed. Please check microphone permissions.")
                }
            }
        }
    }

    func stopRecording() {
        // Note: Python process will continue until duration is reached
        // In a more advanced implementation, we would terminate the process
        stopRecordingTimer()
        isRecording = false
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStartTime = nil
    }

    // MARK: - Python Integration
    private func runPythonAnalyzer(arguments: [String]) -> AnalysisResult? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonExecutable)
        process.arguments = [analyzerScript] + arguments + ["--json"]

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()

            let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()

            if process.terminationStatus == 0 {
                // Parse JSON output
                if let result = parseAnalysisOutput(data: outputData) {
                    return result
                }
            } else {
                // Log error
                if let errorString = String(data: errorData, encoding: .utf8) {
                    print("Python error: \(errorString)")
                }
            }
        } catch {
            print("Failed to run Python analyzer: \(error)")
        }

        return nil
    }

    private func parseAnalysisOutput(data: Data) -> AnalysisResult? {
        // Parse JSON output from Python analyzer
        guard let output = String(data: data, encoding: .utf8) else {
            print("Failed to decode output data")
            return nil
        }

        print("Python output: \(output)")

        // Find the JSON object in the output (skip progress bars and text)
        guard let jsonStart = output.firstIndex(of: "{"),
              let jsonEnd = output.lastIndex(of: "}") else {
            print("No JSON object found in output")
            return nil
        }

        let jsonString = String(output[jsonStart...jsonEnd])
        guard let jsonData = jsonString.data(using: .utf8) else {
            print("Failed to convert JSON string to data")
            return nil
        }

        // Decode JSON
        do {
            let decoder = JSONDecoder()
            let result = try decoder.decode(AnalysisResult.self, from: jsonData)
            print("Successfully parsed JSON result: BPM=\(result.bpm), Key=\(result.keyString)")
            return result
        } catch {
            print("JSON parsing error: \(error)")
            return nil
        }
    }

    private func handleError(_ message: String) {
        errorMessage = message
        print("Error: \(message)")
    }
}
