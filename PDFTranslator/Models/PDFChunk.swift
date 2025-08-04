import Foundation

/// Represents a chunk of PDF content with associated metadata
struct PDFChunk: Identifiable, Codable {
    let id: UUID
    let chunkIndex: Int
    let pageRange: Range<Int>
    let sourceText: String
    let metadata: ChunkMetadata
    
    init(chunkIndex: Int, pageRange: Range<Int>, sourceText: String, metadata: ChunkMetadata) {
        self.id = UUID()
        self.chunkIndex = chunkIndex
        self.pageRange = pageRange
        self.sourceText = sourceText
        self.metadata = metadata
    }
}

/// Metadata associated with a PDF chunk
struct ChunkMetadata: Codable {
    let hasImages: Bool
    let estimatedTokens: Int
    let formattingHints: [FormattingHint]
    let pageCount: Int
    let extractionMethod: ExtractionMethod
    
    init(hasImages: Bool = false, 
         estimatedTokens: Int = 0, 
         formattingHints: [FormattingHint] = [], 
         pageCount: Int = 1,
         extractionMethod: ExtractionMethod = .text) {
        self.hasImages = hasImages
        self.estimatedTokens = estimatedTokens
        self.formattingHints = formattingHints
        self.pageCount = pageCount
        self.extractionMethod = extractionMethod
    }
}

/// Formatting hints to preserve document structure
enum FormattingHint: String, Codable, CaseIterable {
    case header1 = "h1"
    case header2 = "h2"
    case header3 = "h3"
    case bulletPoint = "bullet"
    case numberedList = "numbered"
    case paragraph = "paragraph"
    case table = "table"
    case caption = "caption"
    case footer = "footer"
    case bold = "bold"
    case italic = "italic"
}

/// Method used to extract text from PDF
enum ExtractionMethod: String, Codable {
    case text = "text"
    case ocr = "ocr"
    case hybrid = "hybrid"
}

// MARK: - Extensions

extension Range where Bound == Int {
    /// Custom encoding for Range<Int> since it's not Codable by default
    private enum CodingKeys: String, CodingKey {
        case lowerBound, upperBound
    }
}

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

extension PDFChunk {
    /// Calculate estimated tokens using simple heuristic (4 characters ≈ 1 token)
    static func estimateTokens(for text: String) -> Int {
        return max(1, text.count / 4)
    }
    
    /// Check if chunk is likely to exceed GPT-4 token limits
    var exceedsTokenLimit: Bool {
        return metadata.estimatedTokens > 3000 // Conservative limit for GPT-4
    }
    
    /// Get a brief description of the chunk for debugging
    var description: String {
        return "Chunk \(chunkIndex): Pages \(pageRange.lowerBound+1)-\(pageRange.upperBound), \(metadata.estimatedTokens) tokens, \(metadata.extractionMethod.rawValue)"
    }
}