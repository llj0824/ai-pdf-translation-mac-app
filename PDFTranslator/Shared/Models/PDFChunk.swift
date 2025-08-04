import Foundation

/// Mock PDFChunk model for Agent 3 development
/// This will be replaced by Agent 2's implementation
struct PDFChunk: Identifiable, Codable, Sendable {
    let id: UUID
    let chunkIndex: Int
    let pageRange: Range<Int>
    let sourceText: String
    let metadata: ChunkMetadata
    
    init(id: UUID = UUID(), chunkIndex: Int, pageRange: Range<Int>, sourceText: String, metadata: ChunkMetadata = ChunkMetadata()) {
        self.id = id
        self.chunkIndex = chunkIndex
        self.pageRange = pageRange
        self.sourceText = sourceText
        self.metadata = metadata
    }
}

struct ChunkMetadata: Codable, Sendable {
    let hasImages: Bool
    let estimatedTokens: Int
    let formattingHints: [FormattingHint]
    
    init(hasImages: Bool = false, estimatedTokens: Int = 0, formattingHints: [FormattingHint] = []) {
        self.hasImages = hasImages
        self.estimatedTokens = estimatedTokens
        self.formattingHints = formattingHints
    }
}

enum FormattingHint: String, Codable, CaseIterable, Sendable {
    case bold
    case italic
    case header
    case bullet
    case table
    case quote
}

// Extension to support Range<Int> Codable
extension Range: Codable where Bound: Codable {
    enum CodingKeys: String, CodingKey {
        case lowerBound, upperBound
    }
    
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
}