import Foundation
import AppKit

/// Service responsible for reassembling translated chunks into a cohesive document
public class DocumentAssembler: DocumentAssemblerProtocol {
    
    // MARK: - Properties
    
    private let fontManager: NSFontManager
    
    // MARK: - Initialization
    
    public init() {
        self.fontManager = NSFontManager.shared
    }
    
    // MARK: - DocumentAssemblerProtocol
    
    public func assembleDocument(from results: [TranslationResult]) async throws -> AssembledDocument {
        // Validate input
        guard !results.isEmpty else {
            throw ExportError.incompleteTranslation([])
        }
        
        // Check for missing chunks
        let missingChunks = validateCompleteness(of: results)
        if !missingChunks.isEmpty {
            throw ExportError.incompleteTranslation(missingChunks)
        }
        
        // Sort results by chunk index to ensure proper order
        let sortedResults = results.sorted { $0.chunkIndex < $1.chunkIndex }
        
        // Create attributed string with formatted content
        let attributedContent = try await createAttributedContent(from: sortedResults)
        
        // Extract metadata
        let metadata = createDocumentMetadata(from: sortedResults)
        
        // Calculate original page count
        let originalPageCount = calculateOriginalPageCount(from: sortedResults)
        
        return AssembledDocument(
            content: attributedContent,
            metadata: metadata,
            originalPageCount: originalPageCount,
            translationResults: sortedResults
        )
    }
    
    public func validateCompleteness(of results: [TranslationResult]) -> [Int] {
        guard !results.isEmpty else { return [] }
        
        let chunkIndices = Set(results.map { $0.chunkIndex })
        let expectedIndices = Set(0..<results.count)
        
        return Array(expectedIndices.subtracting(chunkIndices)).sorted()
    }
    
    // MARK: - Private Methods
    
    private func createAttributedContent(from results: [TranslationResult]) async throws -> NSAttributedString {
        let finalContent = NSMutableAttributedString()
        
        for (index, result) in results.enumerated() {
            // Add page break between chunks (except for the first)
            if index > 0 {
                addPageBreak(to: finalContent)
            }
            
            // Process the translated text with formatting hints
            let chunkContent = try processChunkContent(result)
            finalContent.append(chunkContent)
            
            // Add some spacing between chunks
            if index < results.count - 1 {
                finalContent.append(NSAttributedString(string: "\n\n"))
            }
        }
        
        return finalContent
    }
    
    private func processChunkContent(_ result: TranslationResult) throws -> NSAttributedString {
        let content = NSMutableAttributedString()
        let text = result.translatedText
        
        // Base attributes
        let baseFont = NSFont.systemFont(ofSize: 12)
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.textColor
        ]
        
        // If no formatting hints, return plain text
        if result.formattingHints.isEmpty {
            content.append(NSAttributedString(string: text, attributes: baseAttributes))
            return content
        }
        
        // Apply formatting based on hints
        let lines = text.components(separatedBy: .newlines)
        
        for (lineIndex, line) in lines.enumerated() {
            if lineIndex > 0 {
                content.append(NSAttributedString(string: "\n"))
            }
            
            let lineAttributes = applyFormattingHints(
                to: baseAttributes,
                hints: result.formattingHints,
                lineIndex: lineIndex
            )
            
            content.append(NSAttributedString(string: line, attributes: lineAttributes))
        }
        
        return content
    }
    
    private func applyFormattingHints(
        to baseAttributes: [NSAttributedString.Key: Any],
        hints: [FormattingHint],
        lineIndex: Int
    ) -> [NSAttributedString.Key: Any] {
        var attributes = baseAttributes
        
        for hint in hints {
            switch hint {
            case .heading1:
                attributes[.font] = NSFont.boldSystemFont(ofSize: 24)
                attributes[.foregroundColor] = NSColor.textColor
                
            case .heading2:
                attributes[.font] = NSFont.boldSystemFont(ofSize: 20)
                attributes[.foregroundColor] = NSColor.textColor
                
            case .heading3:
                attributes[.font] = NSFont.boldSystemFont(ofSize: 16)
                attributes[.foregroundColor] = NSColor.textColor
                
            case .bold:
                if let currentFont = attributes[.font] as? NSFont {
                    attributes[.font] = NSFont.boldSystemFont(ofSize: currentFont.pointSize)
                }
                
            case .italic:
                if let currentFont = attributes[.font] as? NSFont {
                    let fontDescriptor = currentFont.fontDescriptor.withSymbolicTraits(.italic)
                    attributes[.font] = NSFont(descriptor: fontDescriptor, size: currentFont.pointSize) ?? currentFont
                }
                
            case .underline:
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
                
            case .bulletPoint:
                // Add bullet point prefix
                attributes[.paragraphStyle] = createBulletParagraphStyle()
                
            case .numberedList:
                // Numbering will be handled at a higher level
                attributes[.paragraphStyle] = createNumberedParagraphStyle()
                
            case .blockQuote:
                attributes[.paragraphStyle] = createBlockQuoteParagraphStyle()
                attributes[.foregroundColor] = NSColor.secondaryLabelColor
                
            case .code:
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
                attributes[.backgroundColor] = NSColor.controlBackgroundColor
                
            case .pageBreak:
                // Page breaks are handled separately
                break
                
            case .paragraph:
                attributes[.paragraphStyle] = createStandardParagraphStyle()
            }
        }
        
        return attributes
    }
    
    private func createBulletParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = 0
        style.headIndent = 20
        style.tabStops = [NSTextTab(textAlignment: .left, location: 20)]
        return style
    }
    
    private func createNumberedParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = 0
        style.headIndent = 25
        style.tabStops = [NSTextTab(textAlignment: .left, location: 25)]
        return style
    }
    
    private func createBlockQuoteParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = 30
        style.headIndent = 30
        style.tailIndent = -30
        return style
    }
    
    private func createStandardParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.paragraphSpacing = 6
        return style
    }
    
    private func addPageBreak(to content: NSMutableAttributedString) {
        let pageBreakAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 1),
            .foregroundColor: NSColor.clear
        ]
        
        // Add a page break character (form feed)
        content.append(NSAttributedString(string: "\u{0C}", attributes: pageBreakAttributes))
    }
    
    private func createDocumentMetadata(from results: [TranslationResult]) -> DocumentMetadata {
        let now = Date()
        
        // Extract the first translation's timestamp as creation reference
        let creationDate = results.first?.timestamp ?? now
        
        // Calculate total tokens used
        let totalTokens = results.reduce(0) { $0 + $1.tokenUsage.totalTokens }
        let totalCost = results.reduce(0.0) { $0 + $1.tokenUsage.estimatedCost }
        
        let subject = "Translated document - \(totalTokens) tokens used (Cost: $\(String(format: "%.4f", totalCost)))"
        
        return DocumentMetadata(
            title: "Translated Document",
            author: nil,
            subject: subject,
            creator: "PDF Translator",
            producer: "PDF Translator for macOS",
            creationDate: creationDate,
            modificationDate: now,
            sourceLanguage: nil, // Will be set by calling service
            targetLanguage: nil  // Will be set by calling service
        )
    }
    
    private func calculateOriginalPageCount(from results: [TranslationResult]) -> Int {
        let allPageRanges = results.map { $0.pageRange }
        let maxPage = allPageRanges.compactMap { $0.upperBound }.max() ?? 0
        return maxPage
    }
}

// MARK: - Extensions

extension DocumentAssembler {
    /// Creates a mock assembled document for testing purposes
    public static func createMockDocument() -> AssembledDocument {
        let mockResults: [TranslationResult] = [
            TranslationResult(
                chunkId: UUID(),
                chunkIndex: 0,
                pageRange: 0..<2,
                originalText: "Original text page 1-2",
                translatedText: "Translated text page 1-2\nWith multiple lines\nAnd proper formatting",
                tokenUsage: TokenUsage(promptTokens: 100, completionTokens: 150, totalTokens: 250, estimatedCost: 0.005),
                formattingHints: [.heading1, .paragraph]
            ),
            TranslationResult(
                chunkId: UUID(),
                chunkIndex: 1,
                pageRange: 2..<4,
                originalText: "Original text page 3-4",
                translatedText: "Translated text page 3-4\nThis contains bold text and italic text",
                tokenUsage: TokenUsage(promptTokens: 120, completionTokens: 180, totalTokens: 300, estimatedCost: 0.006),
                formattingHints: [.bold, .italic, .paragraph]
            )
        ]
        
        let assembler = DocumentAssembler()
        return try! assembler.assembleDocument(from: mockResults).get()
    }
}

// Helper extension to make async throwing functions work with try!
extension DocumentAssembler {
    private func assembleDocument(from results: [TranslationResult]) -> Result<AssembledDocument, Error> {
        do {
            let document = try Task.synchronous {
                try await self.assembleDocument(from: results)
            }
            return .success(document)
        } catch {
            return .failure(error)
        }
    }
}

extension Task where Success == Void, Failure == Never {
    static func synchronous<T>(operation: @escaping () async throws -> T) throws -> T {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<T, Error>?
        
        Task {
            do {
                let value = try await operation()
                result = .success(value)
            } catch {
                result = .failure(error)
            }
            semaphore.signal()
        }
        
        semaphore.wait()
        return try result!.get()
    }
}