import Foundation

/// Result of a successful translation operation
struct TranslationResult: Identifiable, Codable, Sendable {
    let id: UUID
    let chunkId: UUID
    let chunkIndex: Int
    let translatedText: String
    let tokenUsage: TokenUsage
    let translationTime: TimeInterval
    let retryCount: Int
    
    init(chunkId: UUID, chunkIndex: Int, translatedText: String, tokenUsage: TokenUsage, translationTime: TimeInterval = 0, retryCount: Int = 0) {
        self.id = UUID()
        self.chunkId = chunkId
        self.chunkIndex = chunkIndex
        self.translatedText = translatedText
        self.tokenUsage = tokenUsage
        self.translationTime = translationTime
        self.retryCount = retryCount
    }
}

/// OpenAI API response structure
struct OpenAIResponse: Codable, Sendable {
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [OpenAIChoice]
    let usage: TokenUsage
}

struct OpenAIChoice: Codable, Sendable {
    let index: Int
    let message: OpenAIMessage
    let finishReason: String?
    
    enum CodingKeys: String, CodingKey {
        case index, message
        case finishReason = "finish_reason"
    }
}

/// Translation progress information
struct TranslationProgress: Sendable {
    let completed: Int
    let total: Int
    let currentChunkIndex: Int?
    let estimatedTimeRemaining: TimeInterval?
    
    var percentage: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }
    
    init(completed: Int, total: Int, currentChunkIndex: Int? = nil, estimatedTimeRemaining: TimeInterval? = nil) {
        self.completed = completed
        self.total = total
        self.currentChunkIndex = currentChunkIndex
        self.estimatedTimeRemaining = estimatedTimeRemaining
    }
}