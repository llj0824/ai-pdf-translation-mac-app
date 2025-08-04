import Foundation
import Vision
import VisionKit
import PDFKit
import OSLog

/// Protocol for OCR operations
protocol OCRServiceProtocol {
    func performOCR(on pages: [ExtractedText], from document: PDFDocument) async -> [ExtractedText]
    func performOCR(on page: PDFPage, at index: Int) async throws -> ExtractedText
    var isAvailable: Bool { get }
}

/// Service responsible for performing OCR on PDF pages using VisionKit
@available(macOS 12.0, *)
class OCRService: OCRServiceProtocol {
    
    private let logger = Logger(subsystem: "com.pdftranslator.app", category: "OCRService")
    
    // OCR Configuration
    private let recognitionLevel: VNRequestTextRecognitionLevel = .accurate
    private let supportedLanguages: [String] = ["en-US", "es-ES", "fr-FR", "de-DE", "it-IT", "pt-BR", "ru-RU", "ja-JP", "ko-KR", "zh-Hans", "zh-Hant"]
    private let maxConcurrentOCROperations = 3
    
    var isAvailable: Bool {
        if #available(macOS 12.0, *) {
            return VNRecognizeTextRequest.supportedRecognitionLanguages(for: recognitionLevel, revision: VNRecognizeTextRequestRevision2).count > 0
        } else {
            return false
        }
    }
    
    // MARK: - Public Methods
    
    func performOCR(on pages: [ExtractedText], from document: PDFDocument) async -> [ExtractedText] {
        guard isAvailable else {
            logger.warning("OCR not available on this system")
            return pages
        }
        
        logger.info("Starting OCR on \(pages.count) pages")
        
        var ocrResults: [ExtractedText] = []
        
        // Process pages in batches to limit memory usage
        let batchSize = maxConcurrentOCROperations
        for batch in stride(from: 0, to: pages.count, by: batchSize) {
            let endIndex = min(batch + batchSize, pages.count)
            let batchPages = Array(pages[batch..<endIndex])
            
            // Process batch concurrently
            let batchTasks = batchPages.map { extractedPage in
                Task {
                    do {
                        guard let pdfPage = document.page(at: extractedPage.pageIndex) else {
                            logger.error("Could not get PDF page at index \(extractedPage.pageIndex)")
                            return extractedPage
                        }
                        
                        return try await performOCR(on: pdfPage, at: extractedPage.pageIndex)
                    } catch {
                        logger.error("OCR failed for page \(extractedPage.pageIndex): \(error.localizedDescription)")
                        return extractedPage
                    }
                }
            }
            
            // Wait for batch to complete
            for task in batchTasks {
                let result = await task.value
                ocrResults.append(result)
            }
        }
        
        // Sort results by page index
        ocrResults.sort { $0.pageIndex < $1.pageIndex }
        
        logger.info("OCR completed for \(ocrResults.count) pages")
        return ocrResults
    }
    
    func performOCR(on page: PDFPage, at index: Int) async throws -> ExtractedText {
        guard isAvailable else {
            throw OCRError.ocrNotAvailable
        }
        
        // Convert PDF page to image
        let pageImage = try await renderPageToImage(page)
        
        // Perform OCR
        let ocrResult = try await recognizeText(in: pageImage)
        
        // Analyze formatting from OCR result
        let formattingHints = analyzeOCRFormatting(ocrResult)
        
        return ExtractedText(
            pageIndex: index,
            text: ocrResult.text,
            attributedText: nil, // OCR doesn't preserve original formatting
            bounds: page.bounds(for: .mediaBox),
            confidence: ocrResult.confidence,
            formattingHints: formattingHints
        )
    }
    
    // MARK: - Private Methods
    
    private func renderPageToImage(_ page: PDFPage) async throws -> CGImage {
        let pageRect = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0 // Higher scale for better OCR accuracy
        let scaledSize = CGSize(width: pageRect.width * scale, height: pageRect.height * scale)
        
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
            throw OCRError.imageRenderingFailed("Could not create color space")
        }
        
        guard let context = CGContext(
            data: nil,
            width: Int(scaledSize.width),
            height: Int(scaledSize.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw OCRError.imageRenderingFailed("Could not create graphics context")
        }
        
        // Set white background
        context.setFillColor(CGColor.white)
        context.fill(CGRect(origin: .zero, size: scaledSize))
        
        // Scale and render PDF page
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -pageRect.minX, y: -pageRect.minY)
        
        page.draw(with: .mediaBox, to: context)
        
        guard let cgImage = context.makeImage() else {
            throw OCRError.imageRenderingFailed("Could not create image from context")
        }
        
        return cgImage
    }
    
    private func recognizeText(in image: CGImage) async throws -> OCRResult {
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                    return
                }
                
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(throwing: OCRError.noTextFound)
                    return
                }
                
                let result = self.processOCRObservations(observations)
                continuation.resume(returning: result)
            }
            
            // Configure request
            request.recognitionLevel = recognitionLevel
            request.usesLanguageCorrection = true
            
            // Set supported languages if available
            if #available(macOS 13.0, *) {
                let availableLanguages = VNRecognizeTextRequest.supportedRecognitionLanguages(
                    for: recognitionLevel,
                    revision: VNRecognizeTextRequestRevision3
                )
                let languagesToUse = supportedLanguages.filter { availableLanguages.contains($0) }
                if !languagesToUse.isEmpty {
                    request.recognitionLanguages = Array(languagesToUse.prefix(3)) // Limit to 3 languages for performance
                }
            }
            
            // Perform request
            let handler = VNImageRequestHandler(cgImage: image)
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
            }
        }
    }
    
    private func processOCRObservations(_ observations: [VNRecognizedTextObservation]) -> OCRResult {
        var textLines: [OCRTextLine] = []
        var totalConfidence: Float = 0.0
        var observationCount = 0
        
        for observation in observations {
            guard let topCandidate = observation.topCandidates(1).first else { continue }
            
            let textLine = OCRTextLine(
                text: topCandidate.string,
                confidence: topCandidate.confidence,
                boundingBox: observation.boundingBox
            )
            
            textLines.append(textLine)
            totalConfidence += topCandidate.confidence
            observationCount += 1
        }
        
        // Sort text lines by vertical position (top to bottom)
        textLines.sort { line1, line2 in
            // Vision framework uses bottom-left origin, so higher Y means closer to top
            line1.boundingBox.origin.y > line2.boundingBox.origin.y
        }
        
        let combinedText = textLines.map { $0.text }.joined(separator: "\n")
        let averageConfidence = observationCount > 0 ? totalConfidence / Float(observationCount) : 0.0
        
        return OCRResult(
            text: combinedText,
            confidence: averageConfidence,
            textLines: textLines
        )
    }
    
    private func analyzeOCRFormatting(_ ocrResult: OCRResult) -> [FormattingHint] {
        var hints: [FormattingHint] = []
        
        for line in ocrResult.textLines {
            let trimmedText = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Detect headers (usually have higher confidence and specific patterns)
            if line.confidence > 0.9 && isLikelyHeader(trimmedText) {
                if trimmedText.count < 30 {
                    hints.append(.header1)
                } else if trimmedText.count < 60 {
                    hints.append(.header2)
                } else {
                    hints.append(.header3)
                }
            }
            
            // Detect bullet points
            if trimmedText.hasPrefix("•") || trimmedText.hasPrefix("▪") || 
               trimmedText.hasPrefix("◦") || trimmedText.hasPrefix("-") {
                hints.append(.bulletPoint)
            }
            
            // Detect numbered lists
            if trimmedText.range(of: "^\\d+[.))]\\s", options: .regularExpression) != nil {
                hints.append(.numberedList)
            }
            
            // Detect table-like content (multiple columns detected by spacing)
            if detectTableContent(line) {
                hints.append(.table)
            }
        }
        
        return Array(Set(hints))
    }
    
    private func isLikelyHeader(_ text: String) -> Bool {
        // Headers are typically:
        // - Shorter than regular paragraphs
        // - Don't end with periods
        // - May be in title case or all caps
        // - Often appear at the beginning of lines
        
        guard text.count < 100 else { return false }
        guard !text.hasSuffix(".") else { return false }
        
        // Check for title case
        let words = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let titleCaseWords = words.filter { $0.first?.isUppercase == true }
        
        return titleCaseWords.count >= words.count / 2
    }
    
    private func detectTableContent(_ line: OCRTextLine) -> Bool {
        // Simple heuristic: if text has multiple "columns" separated by significant spaces
        let text = line.text
        let components = text.components(separatedBy: "  ") // Two or more spaces
        return components.count >= 3 && components.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

// MARK: - Supporting Types

private struct OCRResult {
    let text: String
    let confidence: Float
    let textLines: [OCRTextLine]
}

private struct OCRTextLine {
    let text: String
    let confidence: Float
    let boundingBox: CGRect
}

enum OCRError: LocalizedError {
    case ocrNotAvailable
    case imageRenderingFailed(String)
    case recognitionFailed(String)
    case noTextFound
    
    var errorDescription: String? {
        switch self {
        case .ocrNotAvailable:
            return "OCR is not available on this system"
        case .imageRenderingFailed(let reason):
            return "Failed to render PDF page as image: \(reason)"
        case .recognitionFailed(let reason):
            return "Text recognition failed: \(reason)"
        case .noTextFound:
            return "No text was found in the image"
        }
    }
}

// MARK: - Fallback Implementation for older macOS versions

class LegacyOCRService: OCRServiceProtocol {
    var isAvailable: Bool { false }
    
    func performOCR(on pages: [ExtractedText], from document: PDFDocument) async -> [ExtractedText] {
        // Return original pages without OCR enhancement
        return pages
    }
    
    func performOCR(on page: PDFPage, at index: Int) async throws -> ExtractedText {
        throw OCRError.ocrNotAvailable
    }
}