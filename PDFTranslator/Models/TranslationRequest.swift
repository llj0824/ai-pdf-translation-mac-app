import Foundation

/// Request model for OpenAI translation API
struct TranslationRequest: Codable, Sendable {
    let chunk: PDFChunk
    let targetLanguage: String
    let temperature: Double
    let model: String
    let maxRetries: Int
    
    init(chunk: PDFChunk, targetLanguage: String, temperature: Double = 0.3, model: String = "gpt-4o", maxRetries: Int = 3) {
        self.chunk = chunk
        self.targetLanguage = targetLanguage
        self.temperature = temperature
        self.model = model
        self.maxRetries = maxRetries
    }
}

/// OpenAI API request structure
struct OpenAIRequest: Codable, Sendable {
    let model: String
    let messages: [OpenAIMessage]
    let temperature: Double
    let maxTokens: Int?
    
    enum CodingKeys: String, CodingKey {
        case model, messages, temperature
        case maxTokens = "max_tokens"
    }
    
    init(model: String, messages: [OpenAIMessage], temperature: Double, maxTokens: Int? = nil) {
        self.model = model
        self.messages = messages
        self.temperature = temperature
        self.maxTokens = maxTokens
    }
}

struct OpenAIMessage: Codable, Sendable {
    let role: String
    let content: String
    
    init(role: MessageRole, content: String) {
        self.role = role.rawValue
        self.content = content
    }
}

enum MessageRole: String, Codable, CaseIterable, Sendable {
    case system = "system"
    case user = "user"
    case assistant = "assistant"
}

/// Token usage tracking
struct TokenUsage: Codable, Sendable {
    let promptTokens: Int
    let completionTokens: Int
    let totalTokens: Int
    
    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }
    
    init(promptTokens: Int, completionTokens: Int, totalTokens: Int) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }
}