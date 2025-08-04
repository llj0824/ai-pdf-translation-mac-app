import Foundation

/// Main translation service that orchestrates all translation components
@MainActor
final class TranslationService: ObservableObject, TranslationServiceProtocol {
    
    // MARK: - Dependencies
    private let openAIClient: OpenAIClient
    private let concurrencyManager: ConcurrencyManager
    private let retryManager: RetryManager
    
    // MARK: - Configuration
    private var apiKey: String = ""
    private var targetLanguage: String = "English"
    private var maxConcurrency: Int = 5
    private var temperature: Double = 0.3
    private var model: String = "gpt-4o"
    
    // MARK: - State
    @Published var currentProgress: TranslationProgress = TranslationProgress(completed: 0, total: 0)
    @Published var isTranslating: Bool = false
    @Published var lastError: TranslationError?
    
    private var currentTask: Task<[TranslationResult], Error>?
    
    // MARK: - Initialization
    init(
        openAIClient: OpenAIClient = OpenAIClient(),
        concurrencyManager: ConcurrencyManager? = nil,
        retryManager: RetryManager = RetryManager()
    ) {
        self.openAIClient = openAIClient
        self.concurrencyManager = concurrencyManager ?? ConcurrencyManager(maxConcurrentRequests: maxConcurrency)
        self.retryManager = retryManager
    }
    
    // MARK: - Configuration
    func configure(
        apiKey: String,
        targetLanguage: String = "English",
        maxConcurrency: Int = 5,
        temperature: Double = 0.3,
        model: String = "gpt-4o"
    ) {
        self.apiKey = apiKey
        self.targetLanguage = targetLanguage
        self.maxConcurrency = maxConcurrency
        self.temperature = temperature
        self.model = model
    }
    
    // MARK: - TranslationServiceProtocol
    func translateChunks(_ chunks: [PDFChunk]) async throws -> [TranslationResult] {
        guard !apiKey.isEmpty else {
            throw TranslationError.invalidAPIKey
        }
        
        guard !chunks.isEmpty else {
            return []
        }
        
        // Validate chunks for token limits
        try validateChunks(chunks)
        
        // Update state
        isTranslating = true
        lastError = nil
        currentProgress = TranslationProgress(completed: 0, total: chunks.count)
        
        // Reset concurrency manager for new batch
        await concurrencyManager.reset()
        
        do {
            let results = try await performTranslation(chunks)
            
            // Ensure results are in correct order
            let sortedResults = results.sorted { $0.chunkIndex < $1.chunkIndex }
            
            isTranslating = false
            currentProgress = TranslationProgress(completed: sortedResults.count, total: chunks.count)
            
            return sortedResults
            
        } catch {
            isTranslating = false
            let translationError = error as? TranslationError ?? TranslationError.unknownError(underlying: error)
            lastError = translationError
            throw translationError
        }
    }
    
    func cancelAllTranslations() {
        currentTask?.cancel()
        currentTask = nil
        
        Task {
            await concurrencyManager.cancelAll()
        }
        
        isTranslating = false
        currentProgress = TranslationProgress(completed: 0, total: 0)
    }
    
    // MARK: - Private Methods
    private func performTranslation(_ chunks: [PDFChunk]) async throws -> [TranslationResult] {
        // Create translation requests
        let requests = chunks.map { chunk in
            TranslationRequest(
                chunk: chunk,
                targetLanguage: targetLanguage,
                temperature: temperature,
                model: model
            )
        }
        
        // Create progress handler
        let progressHandler: @Sendable (TranslationProgress) -> Void = { [weak self] progress in
            Task { @MainActor in
                self?.currentProgress = progress
            }
        }
        
        // Execute translations with concurrency control
        let results = try await concurrencyManager.performTranslations(
            requests,
            apiKey: apiKey,
            openAIClient: openAIClient,
            progressHandler: progressHandler
        )
        
        return results
    }
    
    private func validateChunks(_ chunks: [PDFChunk]) throws {
        for chunk in chunks {
            let estimatedTokens = chunk.metadata.estimatedTokens
            if estimatedTokens > 15000 { // Conservative limit for GPT-4
                throw TranslationError.chunkTooLarge(tokens: estimatedTokens, limit: 15000)
            }
            
            if chunk.sourceText.isEmpty {
                throw TranslationError.invalidChunkData
            }
        }
    }
    
    // MARK: - Utility Methods
    func estimateTranslationCost(_ chunks: [PDFChunk]) -> TranslationCostEstimate {
        let totalTokens = chunks.reduce(0) { $0 + $1.metadata.estimatedTokens }
        let estimatedCompletionTokens = Int(Double(totalTokens) * 0.8) // Rough estimate
        
        // GPT-4 pricing (approximate, as of 2024)
        let inputCostPer1K: Double = 0.03
        let outputCostPer1K: Double = 0.06
        
        let inputCost = Double(totalTokens) / 1000.0 * inputCostPer1K
        let outputCost = Double(estimatedCompletionTokens) / 1000.0 * outputCostPer1K
        
        return TranslationCostEstimate(
            inputTokens: totalTokens,
            estimatedOutputTokens: estimatedCompletionTokens,
            estimatedCost: inputCost + outputCost,
            currency: "USD"
        )
    }
    
    func getTranslationStatus() async -> TranslationStatus {
        let concurrencyStatus = await concurrencyManager.getStatus()
        
        return TranslationStatus(
            isActive: isTranslating,
            progress: currentProgress,
            activeRequests: concurrencyStatus.activeTaskCount,
            maxConcurrentRequests: concurrencyStatus.maxConcurrentRequests,
            lastError: lastError
        )
    }
}

// MARK: - Protocol Definition
protocol TranslationServiceProtocol: AnyObject {
    func translateChunks(_ chunks: [PDFChunk]) async throws -> [TranslationResult]
    func cancelAllTranslations()
}

// MARK: - Supporting Types
struct TranslationCostEstimate: Sendable {
    let inputTokens: Int
    let estimatedOutputTokens: Int
    let estimatedCost: Double
    let currency: String
    
    var totalTokens: Int {
        inputTokens + estimatedOutputTokens
    }
}

struct TranslationStatus: Sendable {
    let isActive: Bool
    let progress: TranslationProgress
    let activeRequests: Int
    let maxConcurrentRequests: Int
    let lastError: TranslationError?
    
    var utilizationPercentage: Double {
        guard maxConcurrentRequests > 0 else { return 0 }
        return Double(activeRequests) / Double(maxConcurrentRequests) * 100
    }
}

// MARK: - Mock Data for Development
extension TranslationService {
    /// Create mock PDF chunks for testing
    static func createMockChunks(count: Int = 5) -> [PDFChunk] {
        return (0..<count).map { index in
            let sampleTexts = [
                "This is a sample paragraph from a PDF document. It contains multiple sentences and represents typical document content.",
                "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.",
                "Technical documentation often includes complex terminology and detailed explanations that require precise translation.",
                "Financial reports contain numerical data, charts, and analytical content that must be accurately translated.",
                "Academic papers include citations, references, and specialized vocabulary specific to their field of study."
            ]
            
            let text = sampleTexts[index % sampleTexts.count]
            let tokenCount = OpenAIClient.estimateTokenCount(for: text)
            
            return PDFChunk(
                chunkIndex: index,
                pageRange: (index * 2)..<((index + 1) * 2),
                sourceText: text,
                metadata: ChunkMetadata(
                    hasImages: index % 3 == 0,
                    estimatedTokens: tokenCount,
                    formattingHints: index % 2 == 0 ? [.bold, .header] : [.bullet]
                )
            )
        }
    }
    
    /// Test the translation service with mock data
    func testWithMockData() async {
        let mockChunks = Self.createMockChunks(count: 3)
        
        do {
            configure(
                apiKey: "test-key", // This would fail in real usage
                targetLanguage: "Spanish",
                maxConcurrency: 2
            )
            
            let results = try await translateChunks(mockChunks)
            print("✅ Mock translation completed with \(results.count) results")
            
        } catch {
            print("❌ Mock translation failed: \(error)")
        }
    }
}