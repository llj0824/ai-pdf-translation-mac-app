import Foundation

/// Result of translating a single PDF chunk
/// Shared between Agent 3 (Translation Service) and Agent 4 (Export)
public struct TranslationResult: Identifiable, Codable {
    public let id = UUID()
    public let chunkId: UUID
    public let chunkIndex: Int
    public let pageRange: Range<Int>
    public let originalText: String
    public let translatedText: String
    public let tokenUsage: TokenUsage
    public let timestamp: Date
    public let formattingHints: [FormattingHint]
    
    public init(
        chunkId: UUID,
        chunkIndex: Int,
        pageRange: Range<Int>,
        originalText: String,
        translatedText: String,
        tokenUsage: TokenUsage,
        formattingHints: [FormattingHint] = []
    ) {
        self.chunkId = chunkId
        self.chunkIndex = chunkIndex
        self.pageRange = pageRange
        self.originalText = originalText
        self.translatedText = translatedText
        self.tokenUsage = tokenUsage
        self.timestamp = Date()
        self.formattingHints = formattingHints
    }
}

/// Token usage statistics from OpenAI API
public struct TokenUsage: Codable {
    public let promptTokens: Int
    public let completionTokens: Int
    public let totalTokens: Int
    public let estimatedCost: Double
    
    public init(promptTokens: Int, completionTokens: Int, totalTokens: Int, estimatedCost: Double) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
        self.estimatedCost = estimatedCost
    }
}

/// Formatting hints to preserve text structure
public enum FormattingHint: String, Codable, CaseIterable {
    case heading1 = "h1"
    case heading2 = "h2"
    case heading3 = "h3"
    case bold = "bold"
    case italic = "italic"
    case underline = "underline"
    case bulletPoint = "bullet"
    case numberedList = "numbered"
    case blockQuote = "quote"
    case code = "code"
    case pageBreak = "pageBreak"
    case paragraph = "paragraph"
}

// MARK: - Range Codable Support
extension Range: Codable where Bound: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lowerBound = try container.decode(Bound.self, forKey: .lowerBound)
        let upperBound = try container.decode(Bound.self, forKey: .upperBound)
        self = lowerBound..<upperBound
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowerBound, forKey: .lowerBound)
        try container.encode(upperBound, forKey: .upperBound)
    }
    
    private enum CodingKeys: String, CodingKey {
        case lowerBound, upperBound
    }
}