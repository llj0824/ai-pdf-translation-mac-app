import Foundation
import PDFKit
import OSLog

/// Protocol for text extraction operations
protocol TextExtractorProtocol {
    func extractText(from document: PDFDocument) async -> PDFExtractionResult
    func extractText(from page: PDFPage, at index: Int) async -> ExtractedText
}

/// Service responsible for extracting text from PDF documents with formatting preservation
class TextExtractor: TextExtractorProtocol {
    
    private let logger = Logger(subsystem: "com.pdftranslator.app", category: "TextExtractor")
    
    // MARK: - Public Methods
    
    func extractText(from document: PDFDocument) async -> PDFExtractionResult {
        let startTime = CFAbsoluteTimeGetCurrent()
        let totalPages = document.pageCount
        
        logger.info("Extracting text from \(totalPages) pages")
        
        var extractedPages: [ExtractedText] = []
        var errors: [ExtractionError] = []
        var hasImages = false
        
        // Process pages concurrently but limit concurrency to prevent memory issues
        let batchSize = 5
        for batch in stride(from: 0, to: totalPages, by: batchSize) {
            let endIndex = min(batch + batchSize, totalPages)
            let batchTasks = (batch..<endIndex).map { pageIndex in
                Task {
                    do {
                        guard let page = document.page(at: pageIndex) else {
                            return (nil, ExtractionError.pageNotFound(pageIndex))
                        }
                        
                        let extractedText = await self.extractText(from: page, at: pageIndex)
                        return (extractedText, nil)
                    } catch {
                        return (nil, ExtractionError.textExtractionFailed(pageIndex, error.localizedDescription))
                    }
                }
            }
            
            // Wait for batch to complete
            for task in batchTasks {
                let (extracted, error) = await task.value
                
                if let extracted = extracted {
                    extractedPages.append(extracted)
                    // Check for images on this page
                    if !hasImages && await pageHasImages(document.page(at: extracted.pageIndex)) {
                        hasImages = true
                    }
                }
                
                if let error = error {
                    errors.append(error)
                }
            }
        }
        
        // Sort pages by index to maintain order
        extractedPages.sort { $0.pageIndex < $1.pageIndex }
        
        let processingTime = CFAbsoluteTimeGetCurrent() - startTime
        let extractionMethod: ExtractionMethod = errors.isEmpty ? .text : .hybrid
        
        logger.info("Text extraction completed in \(String(format: "%.2f", processingTime))s")
        
        return PDFExtractionResult(
            extractedPages: extractedPages,
            totalPages: totalPages,
            extractionMethod: extractionMethod,
            hasImages: hasImages,
            processingTime: processingTime,
            errors: errors
        )
    }
    
    func extractText(from page: PDFPage, at index: Int) async -> ExtractedText {
        let pageText = page.string ?? ""
        let attributedText = page.attributedString
        let bounds = page.bounds(for: .mediaBox)
        
        // Analyze formatting hints
        let formattingHints = analyzeFormatting(pageText, attributedText)
        
        // Calculate confidence based on text quality
        let confidence = calculateTextConfidence(pageText)
        
        return ExtractedText(
            pageIndex: index,
            text: pageText,
            attributedText: attributedText,
            bounds: bounds,
            confidence: confidence,
            formattingHints: formattingHints
        )
    }
    
    // MARK: - Private Methods
    
    private func analyzeFormatting(_ text: String, _ attributedText: NSAttributedString?) -> [FormattingHint] {
        var hints: [FormattingHint] = []
        
        // Basic text pattern analysis
        let lines = text.components(separatedBy: .newlines)
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Skip empty lines
            guard !trimmed.isEmpty else { continue }
            
            // Detect headers (short lines, often capitalized, no ending punctuation)
            if isLikelyHeader(trimmed) {
                if trimmed.count < 30 && trimmed == trimmed.uppercased() {
                    hints.append(.header1)
                } else if trimmed.count < 50 {
                    hints.append(.header2)
                } else if trimmed.count < 80 {
                    hints.append(.header3)
                }
            }
            
            // Detect bullet points
            if trimmed.hasPrefix("•") || trimmed.hasPrefix("▪") || trimmed.hasPrefix("‣") {
                hints.append(.bulletPoint)
            }
            
            // Detect numbered lists
            if trimmed.range(of: "^\\d+\\.", options: .regularExpression) != nil {
                hints.append(.numberedList)
            }
            
            // Detect table-like content (multiple tabs or aligned spacing)
            if trimmed.components(separatedBy: "\t").count > 2 {
                hints.append(.table)
            }
        }
        
        // Analyze attributed text for formatting
        if let attributedText = attributedText {
            attributedText.enumerateAttributes(in: NSRange(location: 0, length: attributedText.length), options: []) { attributes, range, _ in
                
                if let font = attributes[.font] as? NSFont {
                    // Detect bold text
                    if font.fontDescriptor.symbolicTraits.contains(.bold) {
                        hints.append(.bold)
                    }
                    
                    // Detect italic text
                    if font.fontDescriptor.symbolicTraits.contains(.italic) {
                        hints.append(.italic)
                    }
                }
            }
        }
        
        // Remove duplicates and return
        return Array(Set(hints))
    }
    
    private func isLikelyHeader(_ text: String) -> Bool {
        // Headers are typically:
        // - Short (less than 100 chars)
        // - Don't end with periods
        // - May be all caps
        // - Often contain title case
        
        guard text.count < 100 else { return false }
        guard !text.hasSuffix(".") && !text.hasSuffix("。") else { return false }
        
        // Check for title case or all caps
        let words = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let titleCaseWords = words.filter { word in
            let first = word.first
            return first?.isUppercase == true
        }
        
        // If most words are title case, likely a header
        return titleCaseWords.count >= words.count / 2
    }
    
    private func calculateTextConfidence(_ text: String) -> Float {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Empty text = no confidence
        guard !trimmedText.isEmpty else { return 0.0 }
        
        var confidence: Float = 1.0
        
        // Reduce confidence for very short text
        if trimmedText.count < 10 {
            confidence *= 0.5
        }
        
        // Check for garbled text patterns (common in OCR failures)
        let strangeCharacterRatio = calculateStrangeCharacterRatio(trimmedText)
        confidence *= (1.0 - strangeCharacterRatio)
        
        // Check for repeated characters (often OCR artifacts)
        let repetitionRatio = calculateRepetitionRatio(trimmedText)
        confidence *= (1.0 - repetitionRatio * 0.5)
        
        // Boost confidence for structured text
        if hasStructuredContent(trimmedText) {
            confidence *= 1.1
        }
        
        return max(0.1, min(1.0, confidence))
    }
    
    private func calculateStrangeCharacterRatio(_ text: String) -> Float {
        let totalChars = text.count
        guard totalChars > 0 else { return 0.0 }
        
        let strangeChars = text.filter { char in
            // Characters that are uncommon in normal text
            let unicode = char.unicodeScalars.first?.value ?? 0
            return unicode > 127 && !char.isLetter && !char.isNumber && !char.isPunctuation
        }
        
        return Float(strangeChars.count) / Float(totalChars)
    }
    
    private func calculateRepetitionRatio(_ text: String) -> Float {
        let totalChars = text.count
        guard totalChars > 10 else { return 0.0 }
        
        // Count sequences of repeated characters
        var repeatedChars = 0
        var previousChar: Character?
        var currentRun = 1
        
        for char in text {
            if char == previousChar {
                currentRun += 1
                if currentRun > 2 { // After 3 consecutive chars, count as repetition
                    repeatedChars += 1
                }
            } else {
                currentRun = 1
            }
            previousChar = char
        }
        
        return Float(repeatedChars) / Float(totalChars)
    }
    
    private func hasStructuredContent(_ text: String) -> Bool {
        // Check for common structured content indicators
        return text.contains("\n•") ||           // Bullet points
               text.contains("\n1.") ||          // Numbered lists
               text.contains("\t") ||             // Tabbed content
               text.range(of: "\\n[A-Z][^.]{10,50}\\n", options: .regularExpression) != nil // Headers
    }
    
    private func pageHasImages(_ page: PDFPage?) async -> Bool {
        guard let page = page else { return false }
        
        // Check for image annotations
        for annotation in page.annotations {
            if annotation is PDFAnnotation && annotation.type == "Image" {
                return true
            }
        }
        
        // This is a simplified check - in a real implementation,
        // you might want to analyze the page's content stream for images
        return false
    }
}

// MARK: - Extensions

extension NSFont {
    var isBold: Bool {
        return fontDescriptor.symbolicTraits.contains(.bold)
    }
    
    var isItalic: Bool {
        return fontDescriptor.symbolicTraits.contains(.italic)
    }
}