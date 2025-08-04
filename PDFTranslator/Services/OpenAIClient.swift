import Foundation

/// OpenAI API client with robust error handling and rate limit awareness
@MainActor
final class OpenAIClient: ObservableObject, Sendable {
    private let urlSession: URLSession
    private let baseURL = URL(string: "https://api.openai.com/v1")!
    private let jsonEncoder: JSONEncoder
    private let jsonDecoder: JSONDecoder
    
    // Rate limiting tracking
    private var lastRequestTime: Date = Date.distantPast
    private var requestsInCurrentMinute: Int = 0
    private var minuteWindowStart: Date = Date()
    
    init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
        self.jsonEncoder = JSONEncoder()
        self.jsonDecoder = JSONDecoder()
        
        // Configure URL session for optimal performance
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120.0 // 2 minutes
        config.timeoutIntervalForResource = 300.0 // 5 minutes
        config.waitsForConnectivity = true
        config.allowsCellularAccess = true
        self.urlSession = URLSession(configuration: config)
    }
    
    /// Translate text chunk using OpenAI Chat Completions API
    func translateChunk(_ request: TranslationRequest, apiKey: String) async throws -> TranslationResult {
        let startTime = Date()
        
        // Validate API key
        guard !apiKey.isEmpty else {
            throw TranslationError.invalidAPIKey
        }
        
        // Check for reasonable token limits
        let estimatedTokens = request.chunk.metadata.estimatedTokens
        if estimatedTokens > 15000 { // Conservative limit for gpt-4
            throw TranslationError.tokenLimitExceeded(tokens: estimatedTokens, limit: 15000)
        }
        
        // Build the translation prompt
        let systemPrompt = buildSystemPrompt(targetLanguage: request.targetLanguage)
        let userPrompt = buildUserPrompt(text: request.chunk.sourceText, formattingHints: request.chunk.metadata.formattingHints)
        
        let openAIRequest = OpenAIRequest(
            model: request.model,
            messages: [
                OpenAIMessage(role: .system, content: systemPrompt),
                OpenAIMessage(role: .user, content: userPrompt)
            ],
            temperature: request.temperature,
            maxTokens: nil // Let OpenAI decide
        )
        
        // Make the API request
        let response = try await makeAPIRequest(openAIRequest, apiKey: apiKey)
        
        // Parse the response
        guard let choice = response.choices.first,
              !choice.message.content.isEmpty else {
            throw TranslationError.invalidRequest(message: "Empty response from OpenAI")
        }
        
        let translationTime = Date().timeIntervalSince(startTime)
        
        return TranslationResult(
            chunkId: request.chunk.id,
            chunkIndex: request.chunk.chunkIndex,
            translatedText: choice.message.content.trimmingCharacters(in: .whitespacesAndNewlines),
            tokenUsage: response.usage,
            translationTime: translationTime
        )
    }
    
    private func makeAPIRequest(_ request: OpenAIRequest, apiKey: String) async throws -> OpenAIResponse {
        let url = baseURL.appendingPathComponent("chat/completions")
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("PDFTranslator/1.0", forHTTPHeaderField: "User-Agent")
        
        // Encode request body
        do {
            urlRequest.httpBody = try jsonEncoder.encode(request)
        } catch {
            throw TranslationError.invalidRequest(message: "Failed to encode request: \(error.localizedDescription)")
        }
        
        // Make the request
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await urlSession.data(for: urlRequest)
        } catch {
            // Handle specific network errors
            if let urlError = error as? URLError {
                switch urlError.code {
                case .notConnectedToInternet, .networkConnectionLost:
                    throw TranslationError.noInternetConnection
                case .timedOut:
                    throw TranslationError.requestTimeout
                default:
                    throw TranslationError.networkError(underlying: error)
                }
            }
            throw TranslationError.networkError(underlying: error)
        }
        
        // Check HTTP status
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranslationError.networkError(underlying: URLError(.badServerResponse))
        }
        
        // Handle rate limiting and error responses
        switch httpResponse.statusCode {
        case 200:
            break // Success
        case 401:
            throw TranslationError.invalidAPIKey
        case 429:
            let retryAfter = parseRetryAfter(from: httpResponse)
            throw TranslationError.rateLimited(retryAfter: retryAfter)
        case 402:
            throw TranslationError.quotaExceeded
        case 400...499:
            let errorMessage = parseErrorMessage(from: data)
            throw TranslationError.invalidRequest(message: errorMessage)
        case 500...599:
            let errorMessage = parseErrorMessage(from: data)
            throw TranslationError.serverError(statusCode: httpResponse.statusCode, message: errorMessage)
        default:
            throw TranslationError.serverError(statusCode: httpResponse.statusCode, message: nil)
        }
        
        // Decode response
        do {
            let openAIResponse = try jsonDecoder.decode(OpenAIResponse.self, from: data)
            return openAIResponse
        } catch {
            throw TranslationError.invalidRequest(message: "Failed to decode response: \(error.localizedDescription)")
        }
    }
    
    private func parseRetryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        if let retryAfterString = response.value(forHTTPHeaderField: "Retry-After"),
           let retryAfter = TimeInterval(retryAfterString) {
            return retryAfter
        }
        
        if let rateLimitReset = response.value(forHTTPHeaderField: "x-ratelimit-reset-requests"),
           let resetTime = TimeInterval(rateLimitReset) {
            return max(resetTime - Date().timeIntervalSince1970, 0)
        }
        
        return nil
    }
    
    private func parseErrorMessage(from data: Data) -> String {
        struct ErrorResponse: Codable {
            let error: ErrorDetail
        }
        
        struct ErrorDetail: Codable {
            let message: String
            let type: String?
            let code: String?
        }
        
        guard let errorResponse = try? jsonDecoder.decode(ErrorResponse.self, from: data) else {
            return "Unknown error"
        }
        
        return errorResponse.error.message
    }
    
    private func buildSystemPrompt(targetLanguage: String) -> String {
        return """
        You are a professional document translator. Your task is to translate the given text to \(targetLanguage) while:
        
        1. Maintaining the original meaning and tone precisely
        2. Preserving all formatting, structure, and layout
        3. Keeping technical terms, proper nouns, and brand names appropriate to context
        4. Ensuring natural, fluent expression in the target language
        5. Maintaining consistency with professional translation standards
        
        IMPORTANT: Return ONLY the translated text without any additional commentary, explanations, or meta-text.
        """
    }
    
    private func buildUserPrompt(text: String, formattingHints: [FormattingHint]) -> String {
        var prompt = "Translate the following text to the target language:\n\n\(text)"
        
        if !formattingHints.isEmpty {
            let hintsText = formattingHints.map { $0.rawValue }.joined(separator: ", ")
            prompt += "\n\nNote: This text contains the following formatting elements: \(hintsText). Please preserve these in your translation."
        }
        
        return prompt
    }
}

// MARK: - Token Estimation
extension OpenAIClient {
    /// Rough estimation of token count for text
    /// This is a simplified approximation - actual tokenization may vary
    static func estimateTokenCount(for text: String) -> Int {
        // Rough approximation: 1 token ≈ 4 characters for English
        // This varies significantly by language and content
        let characterCount = text.count
        let wordCount = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.count
        
        // Use word count as primary metric with character fallback
        return max(wordCount, characterCount / 4)
    }
}