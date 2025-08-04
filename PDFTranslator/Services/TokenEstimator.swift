import Foundation

/// Advanced token estimation and optimization utilities
class TokenEstimator {
    
    // Token estimation constants based on GPT tokenizer analysis
    private static let averageCharsPerToken: Double = 4.0
    private static let punctuationTokenRatio: Double = 0.8
    private static let whitespaceTokenRatio: Double = 0.3
    private static let unicodeTokenMultiplier: Double = 1.5
    
    // GPT-4 model limits
    static let gpt4TokenLimit = 8192
    static let gpt4SafeTokenLimit = 7000 // Conservative limit leaving room for response
    static let gpt35TokenLimit = 4096
    static let gpt35SafeTokenLimit = 3500
    
    /// Estimate token count for a given text using improved heuristics
    static func estimateTokens(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        
        let baseTokens = Double(text.count) / averageCharsPerToken
        
        // Adjust for different character types
        var adjustedTokens = baseTokens
        
        // Count different character types
        let punctuationCount = text.filter { $0.isPunctuation }.count
        let whitespaceCount = text.filter { $0.isWhitespace }.count
        let unicodeCount = text.filter { $0.unicodeScalars.first?.value ?? 0 > 127 }.count
        
        // Apply adjustments
        adjustedTokens -= Double(punctuationCount) * (1.0 - punctuationTokenRatio)
        adjustedTokens -= Double(whitespaceCount) * (1.0 - whitespaceTokenRatio)
        adjustedTokens += Double(unicodeCount) * (unicodeTokenMultiplier - 1.0)
        
        // Additional adjustments for structured content
        if text.contains("\n") {
            // Newlines often represent token boundaries
            let lineCount = text.components(separatedBy: .newlines).count
            adjustedTokens += Double(lineCount) * 0.1
        }
        
        if text.contains("```") || text.contains("**") {
            // Markdown formatting adds tokens
            adjustedTokens += Double(text.count) * 0.05
        }
        
        return max(1, Int(adjustedTokens.rounded(.up)))
    }
    
    /// More precise token estimation using word-based analysis
    static func preciseTokenEstimate(for text: String) -> TokenEstimate {
        let words = text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        
        var totalTokens = 0
        var wordTokens = 0
        var punctuationTokens = 0
        var specialTokens = 0
        
        for word in words {
            let wordTokenCount = estimateTokensForWord(word)
            totalTokens += wordTokenCount
            
            if word.allSatisfy({ $0.isPunctuation }) {
                punctuationTokens += wordTokenCount
            } else if word.contains(where: { !$0.isLetter && !$0.isNumber }) {
                specialTokens += wordTokenCount
            } else {
                wordTokens += wordTokenCount
            }
        }
        
        // Add tokens for line breaks and paragraph breaks
        let lineBreaks = text.components(separatedBy: .newlines).count - 1
        totalTokens += lineBreaks / 2 // Rough estimate
        
        return TokenEstimate(
            totalTokens: totalTokens,
            wordTokens: wordTokens,
            punctuationTokens: punctuationTokens,
            specialTokens: specialTokens,
            confidence: calculateEstimateConfidence(for: text)
        )
    }
    
    private static func estimateTokensForWord(_ word: String) -> Int {
        // Very short words are often single tokens
        if word.count <= 3 {
            return 1
        }
        
        // Common prefixes and suffixes
        let prefixes = ["un", "re", "pre", "dis", "mis", "over", "under", "out"]
        let suffixes = ["ing", "ed", "er", "est", "ly", "tion", "sion", "ment"]
        
        var tokenCount = 1
        
        // Check for common prefixes
        for prefix in prefixes {
            if word.lowercased().hasPrefix(prefix) {
                tokenCount += 1
                break
            }
        }
        
        // Check for common suffixes
        for suffix in suffixes {
            if word.lowercased().hasSuffix(suffix) {
                tokenCount += 1
                break
            }
        }
        
        // Long words are likely multiple tokens
        if word.count > 8 {
            tokenCount = max(tokenCount, word.count / 4)
        }
        
        return tokenCount
    }
    
    private static func calculateEstimateConfidence(for text: String) -> Double {
        // Higher confidence for:
        // - Regular English text
        // - Balanced punctuation
        // - Common word patterns
        
        let totalChars = text.count
        guard totalChars > 0 else { return 0.0 }
        
        let letterCount = text.filter { $0.isLetter }.count
        let letterRatio = Double(letterCount) / Double(totalChars)
        
        let spaceCount = text.filter { $0.isWhitespace }.count
        let spaceRatio = Double(spaceCount) / Double(totalChars)
        
        // Good confidence for text with 60-85% letters and 10-20% spaces
        var confidence = 1.0
        
        if letterRatio < 0.6 || letterRatio > 0.9 {
            confidence -= 0.2
        }
        
        if spaceRatio < 0.1 || spaceRatio > 0.3 {
            confidence -= 0.2
        }
        
        // Check for unusual character patterns
        let unicodeCount = text.filter { $0.unicodeScalars.first?.value ?? 0 > 127 }.count
        let unicodeRatio = Double(unicodeCount) / Double(totalChars)
        
        if unicodeRatio > 0.3 {
            confidence -= 0.3 // Less confident with lots of unicode
        }
        
        return max(0.3, confidence)
    }
    
    /// Check if text would fit within model limits
    static func fitsWithinLimit(_ text: String, model: GPTModel) -> Bool {
        let tokenCount = estimateTokens(for: text)
        return tokenCount <= model.safeTokenLimit
    }
    
    /// Split text to fit within token limits while preserving structure
    static func splitTextToFitLimit(_ text: String, model: GPTModel) -> [String] {
        let targetTokens = model.safeTokenLimit
        let currentTokens = estimateTokens(for: text)
        
        guard currentTokens > targetTokens else {
            return [text]
        }
        
        // Try to split at natural boundaries
        var chunks: [String] = []
        
        // First, try splitting by double newlines (paragraphs)
        let paragraphs = text.components(separatedBy: "\n\n")
        var currentChunk = ""
        var currentChunkTokens = 0
        
        for paragraph in paragraphs {
            let paragraphTokens = estimateTokens(for: paragraph)
            
            if currentChunkTokens + paragraphTokens > targetTokens && !currentChunk.isEmpty {
                // Start new chunk
                chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
                currentChunk = paragraph
                currentChunkTokens = paragraphTokens
            } else {
                if !currentChunk.isEmpty {
                    currentChunk += "\n\n"
                    currentChunkTokens += 2 // Approximate tokens for double newline
                }
                currentChunk += paragraph
                currentChunkTokens += paragraphTokens
            }
        }
        
        // Add final chunk
        if !currentChunk.isEmpty {
            chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        
        // If chunks are still too large, split by sentences
        var finalChunks: [String] = []
        for chunk in chunks {
            if estimateTokens(for: chunk) > targetTokens {
                finalChunks.append(contentsOf: splitBySentences(chunk, targetTokens: targetTokens))
            } else {
                finalChunks.append(chunk)
            }
        }
        
        return finalChunks.filter { !$0.isEmpty }
    }
    
    private static func splitBySentences(_ text: String, targetTokens: Int) -> [String] {
        // Split by sentence endings
        let sentences = text.components(separatedBy: ". ")
        var chunks: [String] = []
        var currentChunk = ""
        var currentTokens = 0
        
        for (index, sentence) in sentences.enumerated() {
            let sentenceWithPeriod = index < sentences.count - 1 ? sentence + "." : sentence
            let sentenceTokens = estimateTokens(for: sentenceWithPeriod)
            
            if currentTokens + sentenceTokens > targetTokens && !currentChunk.isEmpty {
                chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
                currentChunk = sentenceWithPeriod
                currentTokens = sentenceTokens
            } else {
                if !currentChunk.isEmpty {
                    currentChunk += " "
                    currentTokens += 1
                }
                currentChunk += sentenceWithPeriod
                currentTokens += sentenceTokens
            }
        }
        
        if !currentChunk.isEmpty {
            chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        
        return chunks
    }
}

// MARK: - Supporting Types

struct TokenEstimate {
    let totalTokens: Int
    let wordTokens: Int
    let punctuationTokens: Int
    let specialTokens: Int
    let confidence: Double
    
    var breakdown: String {
        return """
        Total: \(totalTokens) tokens
        Words: \(wordTokens)
        Punctuation: \(punctuationTokens)
        Special: \(specialTokens)
        Confidence: \(String(format: "%.1f", confidence * 100))%
        """
    }
}

enum GPTModel {
    case gpt35Turbo
    case gpt4
    case gpt4Turbo
    
    var tokenLimit: Int {
        switch self {
        case .gpt35Turbo:
            return TokenEstimator.gpt35TokenLimit
        case .gpt4:
            return TokenEstimator.gpt4TokenLimit
        case .gpt4Turbo:
            return 128000 // GPT-4 Turbo has much higher limit
        }
    }
    
    var safeTokenLimit: Int {
        switch self {
        case .gpt35Turbo:
            return TokenEstimator.gpt35SafeTokenLimit
        case .gpt4:
            return TokenEstimator.gpt4SafeTokenLimit
        case .gpt4Turbo:
            return 100000 // Conservative limit for GPT-4 Turbo
        }
    }
    
    var name: String {
        switch self {
        case .gpt35Turbo:
            return "GPT-3.5 Turbo"
        case .gpt4:
            return "GPT-4"
        case .gpt4Turbo:
            return "GPT-4 Turbo"
        }
    }
}

// MARK: - Extensions

extension PDFChunk {
    /// Update token estimation using advanced estimator
    func withUpdatedTokenEstimate() -> PDFChunk {
        let newEstimate = TokenEstimator.estimateTokens(for: sourceText)
        let updatedMetadata = ChunkMetadata(
            hasImages: metadata.hasImages,
            estimatedTokens: newEstimate,
            formattingHints: metadata.formattingHints,
            pageCount: metadata.pageCount,
            extractionMethod: metadata.extractionMethod
        )
        
        return PDFChunk(
            chunkIndex: chunkIndex,
            pageRange: pageRange,
            sourceText: sourceText,
            metadata: updatedMetadata
        )
    }
    
    /// Check if chunk fits within a specific model's limits
    func fitsWithinModel(_ model: GPTModel) -> Bool {
        return metadata.estimatedTokens <= model.safeTokenLimit
    }
    
    /// Get detailed token analysis
    func getTokenAnalysis() -> TokenEstimate {
        return TokenEstimator.preciseTokenEstimate(for: sourceText)
    }
}