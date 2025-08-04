import Foundation
import SwiftUI
import Combine

/// Main view model managing the translation process
@MainActor
final class TranslationViewModel: TranslationViewModelProtocol {
    // MARK: - Published Properties
    @Published var progress: Double = 0.0
    @Published var status: TranslationStatus = .idle
    @Published var errorMessage: String?
    @Published var isTranslating: Bool = false
    @Published var selectedPDFURL: URL?
    @Published var outputURL: URL?
    
    // MARK: - Private Properties
    private var translationTask: Task<Void, Never>?
    private weak var progressDelegate: TranslationProgressDelegate?
    
    // MARK: - Computed Properties
    var canStartTranslation: Bool {
        return !isTranslating && selectedPDFURL != nil
    }
    
    var canCancelTranslation: Bool {
        return isTranslating && status.isActive
    }
    
    // MARK: - Public Methods
    func startTranslation(pdfURL: URL) async {
        guard !isTranslating else { return }
        
        selectedPDFURL = pdfURL
        isTranslating = true
        progress = 0.0
        errorMessage = nil
        outputURL = nil
        
        updateStatus(.loading)
        
        translationTask = Task {
            do {
                // This is a placeholder implementation
                // The actual translation logic will be implemented by other agents
                await simulateTranslationProcess()
            } catch {
                if !Task.isCancelled {
                    await handleTranslationError(error)
                }
            }
        }
        
        await translationTask?.value
    }
    
    func cancelTranslation() {
        translationTask?.cancel()
        translationTask = nil
        
        updateStatus(.cancelled)
        isTranslating = false
        progress = 0.0
        
        progressDelegate?.translationDidUpdateProgress(progress, status: status)
    }
    
    func reset() {
        cancelTranslation()
        selectedPDFURL = nil
        outputURL = nil
        errorMessage = nil
        progress = 0.0
        updateStatus(.idle)
    }
    
    func setProgressDelegate(_ delegate: TranslationProgressDelegate?) {
        progressDelegate = delegate
    }
    
    // MARK: - Private Methods
    private func updateStatus(_ newStatus: TranslationStatus) {
        status = newStatus
        progressDelegate?.translationDidUpdateProgress(progress, status: status)
    }
    
    private func updateProgress(_ newProgress: Double) {
        progress = max(0.0, min(1.0, newProgress))
        progressDelegate?.translationDidUpdateProgress(progress, status: status)
    }
    
    private func handleTranslationError(_ error: Error) async {
        errorMessage = error.localizedDescription
        updateStatus(.error)
        isTranslating = false
        progressDelegate?.translationDidFail(error: error)
    }
    
    private func handleTranslationCompletion(_ outputURL: URL) async {
        self.outputURL = outputURL
        updateStatus(.completed)
        isTranslating = false
        progress = 1.0
        progressDelegate?.translationDidComplete(outputURL: outputURL)
    }
    
    // MARK: - Placeholder Implementation
    /// Simulates the translation process for testing UI components
    /// This will be replaced with actual translation logic from other agents
    private func simulateTranslationProcess() async throws {
        let steps: [(TranslationStatus, Double, TimeInterval)] = [
            (.loading, 0.1, 0.5),
            (.extracting, 0.3, 1.0),
            (.translating, 0.8, 3.0),
            (.assembling, 0.95, 0.5),
            (.completed, 1.0, 0.1)
        ]
        
        for (stepStatus, stepProgress, duration) in steps {
            if Task.isCancelled { return }
            
            updateStatus(stepStatus)
            
            // Simulate gradual progress within each step
            let startProgress = progress
            let progressDiff = stepProgress - startProgress
            let steps = 10
            
            for i in 0...steps {
                if Task.isCancelled { return }
                
                let interpolatedProgress = startProgress + (progressDiff * Double(i) / Double(steps))
                updateProgress(interpolatedProgress)
                
                try await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000 / Double(steps)))
            }
        }
        
        // Simulate successful completion
        if !Task.isCancelled {
            let mockOutputURL = URL(fileURLWithPath: "/tmp/translated_document.pdf")
            await handleTranslationCompletion(mockOutputURL)
        }
    }
}