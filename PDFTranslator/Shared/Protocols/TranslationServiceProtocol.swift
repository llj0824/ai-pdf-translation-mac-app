import Foundation

/// Protocol defining the translation service interface for other agents
protocol TranslationServiceProtocol: AnyObject {
    /// Translate an array of PDF chunks to the target language
    /// - Parameter chunks: Array of PDF chunks to translate
    /// - Returns: Array of translation results in the same order as input chunks
    /// - Throws: TranslationError for various failure cases
    func translateChunks(_ chunks: [PDFChunk]) async throws -> [TranslationResult]
    
    /// Cancel all active and pending translations
    func cancelAllTranslations()
}

/// Protocol for progress reporting during translation
protocol TranslationProgressDelegate: AnyObject {
    /// Called when translation progress updates
    /// - Parameter progress: Current translation progress
    func translationProgressDidUpdate(_ progress: TranslationProgress)
    
    /// Called when translation completes successfully
    /// - Parameter results: Array of translation results
    func translationDidComplete(_ results: [TranslationResult])
    
    /// Called when translation fails
    /// - Parameter error: The error that caused the failure
    func translationDidFail(with error: TranslationError)
}

/// Protocol for configuration management
protocol TranslationConfigurable {
    /// Configure the translation service
    /// - Parameters:
    ///   - apiKey: OpenAI API key
    ///   - targetLanguage: Target language for translation
    ///   - maxConcurrency: Maximum number of concurrent requests
    ///   - temperature: Translation creativity (0.0-1.0)
    ///   - model: OpenAI model to use
    func configure(
        apiKey: String,
        targetLanguage: String,
        maxConcurrency: Int,
        temperature: Double,
        model: String
    )
}

/// Protocol for translation status monitoring
protocol TranslationStatusProvider {
    /// Get current translation status
    func getTranslationStatus() async -> TranslationStatus
    
    /// Estimate translation cost for given chunks
    /// - Parameter chunks: PDF chunks to estimate cost for
    /// - Returns: Cost estimate information
    func estimateTranslationCost(_ chunks: [PDFChunk]) -> TranslationCostEstimate
}