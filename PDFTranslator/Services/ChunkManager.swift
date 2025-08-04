import Foundation
import OSLog

/// Protocol for chunk management operations
protocol ChunkManagerProtocol {
    func createChunks(from extractionResult: PDFExtractionResult) async throws -> [PDFChunk]
    func optimizeChunks(_ chunks: [PDFChunk]) async throws -> [PDFChunk]
}

/// Configuration for chunk creation
struct ChunkingConfig {
    let defaultPagesPerChunk: Int
    let maxTokensPerChunk: Int
    let minTokensPerChunk: Int
    let allowVariableChunkSize: Bool
    let preservePageBoundaries: Bool
    
    static let `default` = ChunkingConfig(
        defaultPagesPerChunk: 2,
        maxTokensPerChunk: 3000,
        minTokensPerChunk: 100,
        allowVariableChunkSize: true,
        preservePageBoundaries: true
    )
}

/// Service responsible for creating and managing PDF chunks
class ChunkManager: ChunkManagerProtocol {
    
    private let logger = Logger(subsystem: "com.pdftranslator.app", category: "ChunkManager")
    private let config: ChunkingConfig
    
    init(config: ChunkingConfig = .default) {
        self.config = config
    }
    
    // MARK: - Public Methods
    
    func createChunks(from extractionResult: PDFExtractionResult) async throws -> [PDFChunk] {
        logger.info("Creating chunks from \(extractionResult.extractedPages.count) pages")
        
        guard !extractionResult.extractedPages.isEmpty else {
            throw ChunkingError.noContentToChunk
        }
        
        // Sort pages by index to ensure proper order
        let sortedPages = extractionResult.extractedPages.sorted { $0.pageIndex < $1.pageIndex }
        
        var chunks: [PDFChunk] = []
        var currentChunkIndex = 0
        
        // Determine optimal chunking strategy
        let strategy = determineChunkingStrategy(for: extractionResult)
        
        switch strategy {
        case .fixedPageSize:
            chunks = try await createFixedSizeChunks(from: sortedPages, chunkIndex: &currentChunkIndex)
        case .tokenOptimized:
            chunks = try await createTokenOptimizedChunks(from: sortedPages, chunkIndex: &currentChunkIndex)
        case .contentAware:
            chunks = try await createContentAwareChunks(from: sortedPages, chunkIndex: &currentChunkIndex)
        }
        
        // Validate and optimize chunks
        let optimizedChunks = try await optimizeChunks(chunks)
        
        logger.info("Created \(optimizedChunks.count) chunks using \(strategy) strategy")
        return optimizedChunks
    }
    
    func optimizeChunks(_ chunks: [PDFChunk]) async throws -> [PDFChunk] {
        var optimizedChunks: [PDFChunk] = []
        
        for chunk in chunks {
            // Check if chunk exceeds token limit
            if chunk.exceedsTokenLimit {
                // Split oversized chunk
                let splitChunks = try await splitOversizedChunk(chunk)
                optimizedChunks.append(contentsOf: splitChunks)
            } else if chunk.metadata.estimatedTokens < config.minTokensPerChunk && config.allowVariableChunkSize {
                // Mark small chunks for potential merging
                optimizedChunks.append(chunk)
            } else {
                optimizedChunks.append(chunk)
            }
        }
        
        // Merge small adjacent chunks if beneficial
        if config.allowVariableChunkSize {
            optimizedChunks = try await mergeSmallChunks(optimizedChunks)
        }
        
        return optimizedChunks
    }
    
    // MARK: - Private Methods
    
    private func determineChunkingStrategy(for result: PDFExtractionResult) -> ChunkingStrategy {
        let avgTokensPerPage = result.extractedPages.reduce(0) { sum, page in
            sum + PDFChunk.estimateTokens(for: page.text)
        } / max(1, result.extractedPages.count)
        
        let hasVariableContent = result.extractedPages.map { PDFChunk.estimateTokens(for: $0.text) }
            .map { abs($0 - avgTokensPerPage) > avgTokensPerPage / 2 }
            .contains(true)
        
        if hasVariableContent {
            return .contentAware
        } else if avgTokensPerPage > config.maxTokensPerChunk / config.defaultPagesPerChunk {
            return .tokenOptimized
        } else {
            return .fixedPageSize
        }
    }
    
    private func createFixedSizeChunks(from pages: [ExtractedText], chunkIndex: inout Int) async throws -> [PDFChunk] {
        var chunks: [PDFChunk] = []
        
        for i in stride(from: 0, to: pages.count, by: config.defaultPagesPerChunk) {
            let endIndex = min(i + config.defaultPagesPerChunk, pages.count)
            let chunkPages = Array(pages[i..<endIndex])
            
            let chunk = try createChunk(
                from: chunkPages,
                chunkIndex: chunkIndex,
                startPageIndex: i
            )
            
            chunks.append(chunk)
            chunkIndex += 1
        }
        
        return chunks
    }
    
    private func createTokenOptimizedChunks(from pages: [ExtractedText], chunkIndex: inout Int) async throws -> [PDFChunk] {
        var chunks: [PDFChunk] = []
        var currentPages: [ExtractedText] = []
        var currentTokens = 0
        var startPageIndex = 0
        
        for (index, page) in pages.enumerated() {
            let pageTokens = PDFChunk.estimateTokens(for: page.text)
            
            // If adding this page would exceed token limit and we have content, create chunk
            if currentTokens + pageTokens > config.maxTokensPerChunk && !currentPages.isEmpty {
                let chunk = try createChunk(
                    from: currentPages,
                    chunkIndex: chunkIndex,
                    startPageIndex: startPageIndex
                )
                chunks.append(chunk)
                chunkIndex += 1
                
                // Start new chunk
                currentPages = [page]
                currentTokens = pageTokens
                startPageIndex = index
            } else {
                // Add page to current chunk
                currentPages.append(page)
                currentTokens += pageTokens
            }
        }
        
        // Create final chunk if there are remaining pages
        if !currentPages.isEmpty {
            let chunk = try createChunk(
                from: currentPages,
                chunkIndex: chunkIndex,
                startPageIndex: startPageIndex
            )
            chunks.append(chunk)
        }
        
        return chunks
    }
    
    private func createContentAwareChunks(from pages: [ExtractedText], chunkIndex: inout Int) async throws -> [PDFChunk] {
        var chunks: [PDFChunk] = []
        let pageBreaks = findNaturalBreakPoints(in: pages)
        
        var startIndex = 0
        for breakPoint in pageBreaks {
            if breakPoint > startIndex {
                let chunkPages = Array(pages[startIndex..<breakPoint])
                let chunk = try createChunk(
                    from: chunkPages,
                    chunkIndex: chunkIndex,
                    startPageIndex: startIndex
                )
                chunks.append(chunk)
                chunkIndex += 1
                startIndex = breakPoint
            }
        }
        
        // Handle remaining pages
        if startIndex < pages.count {
            let chunkPages = Array(pages[startIndex..<pages.count])
            let chunk = try createChunk(
                from: chunkPages,
                chunkIndex: chunkIndex,
                startPageIndex: startIndex
            )
            chunks.append(chunk)
        }
        
        return chunks
    }
    
    private func createChunk(from pages: [ExtractedText], chunkIndex: Int, startPageIndex: Int) throws -> PDFChunk {
        guard !pages.isEmpty else {
            throw ChunkingError.emptyChunk
        }
        
        let sourceText = pages.map { $0.text }.joined(separator: "\n\n")
        let estimatedTokens = PDFChunk.estimateTokens(for: sourceText)
        
        // Collect all formatting hints
        let allFormattingHints = Array(Set(pages.flatMap { $0.formattingHints }))
        
        // Determine if chunk has images
        let hasImages = pages.contains { !$0.formattingHints.isEmpty }
        
        // Determine extraction method
        let avgConfidence = pages.reduce(0.0) { $0 + $1.confidence } / Float(pages.count)
        let extractionMethod: ExtractionMethod = avgConfidence > 0.9 ? .text : (avgConfidence > 0.5 ? .hybrid : .ocr)
        
        let metadata = ChunkMetadata(
            hasImages: hasImages,
            estimatedTokens: estimatedTokens,
            formattingHints: allFormattingHints,
            pageCount: pages.count,
            extractionMethod: extractionMethod
        )
        
        let pageRange = startPageIndex..<(startPageIndex + pages.count)
        
        return PDFChunk(
            chunkIndex: chunkIndex,
            pageRange: pageRange,
            sourceText: sourceText,
            metadata: metadata
        )
    }
    
    private func findNaturalBreakPoints(in pages: [ExtractedText]) -> [Int] {
        var breakPoints: [Int] = []
        
        for (index, page) in pages.enumerated() {
            // Skip first page
            guard index > 0 else { continue }
            
            let previousPage = pages[index - 1]
            
            // Look for natural breaks:
            // 1. Chapter/section boundaries (headers at start of page)
            // 2. Large content changes
            // 3. Different formatting patterns
            
            if hasNaturalBreak(from: previousPage, to: page) {
                breakPoints.append(index)
            }
        }
        
        // Ensure we don't create chunks that are too large
        var adjustedBreakPoints: [Int] = []
        var lastBreak = 0
        
        for breakPoint in breakPoints {
            let chunkSize = breakPoint - lastBreak
            if chunkSize >= config.defaultPagesPerChunk * 2 {
                // Add intermediate break points
                let intermediateBreaks = stride(
                    from: lastBreak + config.defaultPagesPerChunk,
                    to: breakPoint,
                    by: config.defaultPagesPerChunk
                )
                adjustedBreakPoints.append(contentsOf: intermediateBreaks)
            }
            adjustedBreakPoints.append(breakPoint)
            lastBreak = breakPoint
        }
        
        // Add final break if needed
        if pages.count - lastBreak > config.defaultPagesPerChunk * 2 {
            let finalBreaks = stride(
                from: lastBreak + config.defaultPagesPerChunk,
                to: pages.count,
                by: config.defaultPagesPerChunk
            )
            adjustedBreakPoints.append(contentsOf: finalBreaks)
        }
        
        adjustedBreakPoints.append(pages.count)
        return adjustedBreakPoints.sorted()
    }
    
    private func hasNaturalBreak(from previousPage: ExtractedText, to currentPage: ExtractedText) -> Bool {
        // Check if current page starts with a header
        let currentText = currentPage.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = currentText.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        
        if let firstLine = lines.first {
            // Likely header patterns
            if firstLine.count < 100 && 
               (firstLine == firstLine.uppercased() || 
                firstLine.range(of: "^(Chapter|Section|Part)\\s+\\d+", options: .regularExpression) != nil) {
                return true
            }
        }
        
        // Check for formatting changes
        let previousHints = Set(previousPage.formattingHints)
        let currentHints = Set(currentPage.formattingHints)
        
        if previousHints != currentHints && currentHints.contains(.header1) {
            return true
        }
        
        return false
    }
    
    private func splitOversizedChunk(_ chunk: PDFChunk) async throws -> [PDFChunk] {
        // Simple strategy: split by sentences or paragraphs
        let sentences = chunk.sourceText.components(separatedBy: ". ")
        let targetSentencesPerChunk = sentences.count / 2
        
        guard targetSentencesPerChunk > 0 else {
            return [chunk] // Can't split further
        }
        
        let firstHalfText = sentences.prefix(targetSentencesPerChunk).joined(separator: ". ")
        let secondHalfText = sentences.suffix(sentences.count - targetSentencesPerChunk).joined(separator: ". ")
        
        let midPoint = chunk.pageRange.lowerBound + (chunk.pageRange.count / 2)
        
        let firstChunk = PDFChunk(
            chunkIndex: chunk.chunkIndex,
            pageRange: chunk.pageRange.lowerBound..<midPoint,
            sourceText: firstHalfText,
            metadata: ChunkMetadata(
                hasImages: chunk.metadata.hasImages,
                estimatedTokens: PDFChunk.estimateTokens(for: firstHalfText),
                formattingHints: chunk.metadata.formattingHints,
                pageCount: midPoint - chunk.pageRange.lowerBound,
                extractionMethod: chunk.metadata.extractionMethod
            )
        )
        
        let secondChunk = PDFChunk(
            chunkIndex: chunk.chunkIndex + 1000, // Offset to avoid conflicts
            pageRange: midPoint..<chunk.pageRange.upperBound,
            sourceText: secondHalfText,
            metadata: ChunkMetadata(
                hasImages: chunk.metadata.hasImages,
                estimatedTokens: PDFChunk.estimateTokens(for: secondHalfText),
                formattingHints: chunk.metadata.formattingHints,
                pageCount: chunk.pageRange.upperBound - midPoint,
                extractionMethod: chunk.metadata.extractionMethod
            )
        )
        
        return [firstChunk, secondChunk]
    }
    
    private func mergeSmallChunks(_ chunks: [PDFChunk]) async throws -> [PDFChunk] {
        var mergedChunks: [PDFChunk] = []
        var i = 0
        
        while i < chunks.count {
            let currentChunk = chunks[i]
            
            // Check if we can merge with next chunk
            if i + 1 < chunks.count {
                let nextChunk = chunks[i + 1]
                let combinedTokens = currentChunk.metadata.estimatedTokens + nextChunk.metadata.estimatedTokens
                
                if combinedTokens < config.maxTokensPerChunk &&
                   currentChunk.metadata.estimatedTokens < config.minTokensPerChunk {
                    // Merge chunks
                    let mergedChunk = try mergeChunks(currentChunk, nextChunk)
                    mergedChunks.append(mergedChunk)
                    i += 2 // Skip next chunk since it's merged
                    continue
                }
            }
            
            mergedChunks.append(currentChunk)
            i += 1
        }
        
        return mergedChunks
    }
    
    private func mergeChunks(_ first: PDFChunk, _ second: PDFChunk) throws -> PDFChunk {
        let combinedText = first.sourceText + "\n\n" + second.sourceText
        let combinedTokens = PDFChunk.estimateTokens(for: combinedText)
        let combinedFormattingHints = Array(Set(first.metadata.formattingHints + second.metadata.formattingHints))
        
        let mergedMetadata = ChunkMetadata(
            hasImages: first.metadata.hasImages || second.metadata.hasImages,
            estimatedTokens: combinedTokens,
            formattingHints: combinedFormattingHints,
            pageCount: first.metadata.pageCount + second.metadata.pageCount,
            extractionMethod: first.metadata.extractionMethod
        )
        
        let combinedRange = first.pageRange.lowerBound..<second.pageRange.upperBound
        
        return PDFChunk(
            chunkIndex: first.chunkIndex,
            pageRange: combinedRange,
            sourceText: combinedText,
            metadata: mergedMetadata
        )
    }
}

// MARK: - Supporting Types

private enum ChunkingStrategy {
    case fixedPageSize
    case tokenOptimized
    case contentAware
}

enum ChunkingError: LocalizedError {
    case noContentToChunk
    case emptyChunk
    case invalidConfiguration
    
    var errorDescription: String? {
        switch self {
        case .noContentToChunk:
            return "No content available for chunking"
        case .emptyChunk:
            return "Cannot create empty chunk"
        case .invalidConfiguration:
            return "Invalid chunking configuration"
        }
    }
}