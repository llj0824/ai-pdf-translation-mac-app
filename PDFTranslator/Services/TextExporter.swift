import Foundation
import AppKit

/// Service responsible for exporting assembled documents to plain text format
public class TextExporter: TextExporterProtocol {
    
    // MARK: - Properties
    
    public let supportedFormat: ExportFormat = .text(TextExportOptions())
    
    // MARK: - Initialization
    
    public init() {}
    
    // MARK: - TextExporterProtocol
    
    public func exportToText(
        _ document: AssembledDocument,
        to url: URL,
        options: TextExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL {
        return try await exportDocument(
            document,
            to: url,
            options: .text(options),
            progressHandler: progressHandler
        )
    }
    
    // MARK: - DocumentExporterProtocol
    
    public func exportDocument(
        _ document: AssembledDocument,
        to url: URL,
        options: ExportFormat,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL {
        guard case .text(let textOptions) = options else {
            throw ExportError.invalidFormat
        }
        
        // Validate destination
        guard url.isFileURL else {
            throw ExportError.invalidDestination
        }
        
        progressHandler?(ExportProgress(
            completedPages: 0,
            totalPages: document.originalPageCount,
            currentOperation: "Preparing text export..."
        ))
        
        do {
            // Convert document to text
            let textContent = try await createTextContent(
                from: document,
                options: textOptions,
                progressHandler: progressHandler
            )
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Saving text file..."
            ))
            
            // Write to file with proper encoding
            try await writeTextContent(textContent, to: url, options: textOptions)
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Export completed"
            ))
            
            return url
            
        } catch {
            throw ExportError.fileWriteError(error)
        }
    }
    
    // MARK: - Private Methods
    
    private func createTextContent(
        from document: AssembledDocument,
        options: TextExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> String {
        
        var textContent = ""
        let totalResults = document.translationResults.count
        
        // Add document header if preserving formatting
        if options.preserveFormatting {
            textContent += createDocumentHeader(from: document.metadata)
            textContent += options.lineEnding.value
        }
        
        // Process each translation result
        for (index, result) in document.translationResults.enumerated() {
            
            // Update progress
            let progress = Double(index) / Double(totalResults)
            progressHandler?(ExportProgress(
                completedPages: Int(progress * Double(document.originalPageCount)),
                totalPages: document.originalPageCount,
                currentOperation: "Processing chunk \(index + 1) of \(totalResults)..."
            ))
            
            // Add page separator if needed
            if index > 0 && options.includePageBreaks {
                textContent += createPageSeparator(options: options)
            }
            
            // Process the chunk content
            let chunkText = processChunkContent(result, options: options)
            textContent += chunkText
            
            // Add spacing between chunks
            if index < totalResults - 1 {
                textContent += options.lineEnding.value + options.lineEnding.value
            }
        }
        
        // Add document footer if preserving formatting
        if options.preserveFormatting {
            textContent += options.lineEnding.value
            textContent += createDocumentFooter(from: document.metadata, results: document.translationResults)
        }
        
        return textContent
    }
    
    private func processChunkContent(_ result: TranslationResult, options: TextExportOptions) -> String {
        var content = ""
        
        if options.preserveFormatting {
            // Add chunk header with page information
            content += "--- Page \(result.pageRange.lowerBound + 1)-\(result.pageRange.upperBound) ---"
            content += options.lineEnding.value
            
            // Process text with formatting hints
            content += processFormattedText(result.translatedText, hints: result.formattingHints, options: options)
        } else {
            // Simple text extraction
            content += cleanText(result.translatedText, options: options)
        }
        
        return content
    }
    
    private func processFormattedText(_ text: String, hints: [FormattingHint], options: TextExportOptions) -> String {
        var formattedText = text
        
        // Apply text-based formatting based on hints
        for hint in hints {
            switch hint {
            case .heading1:
                formattedText = formatAsHeading(formattedText, level: 1, options: options)
            case .heading2:
                formattedText = formatAsHeading(formattedText, level: 2, options: options)
            case .heading3:
                formattedText = formatAsHeading(formattedText, level: 3, options: options)
            case .bold:
                formattedText = formatAsBold(formattedText)
            case .italic:
                formattedText = formatAsItalic(formattedText)
            case .underline:
                formattedText = formatAsUnderlined(formattedText)
            case .bulletPoint:
                formattedText = formatAsBulletList(formattedText, options: options)
            case .numberedList:
                formattedText = formatAsNumberedList(formattedText, options: options)
            case .blockQuote:
                formattedText = formatAsBlockQuote(formattedText, options: options)
            case .code:
                formattedText = formatAsCode(formattedText, options: options)
            case .pageBreak:
                if options.includePageBreaks {
                    formattedText += options.lineEnding.value + "--- PAGE BREAK ---" + options.lineEnding.value
                }
            case .paragraph:
                // Already handled by default text processing
                break
            }
        }
        
        return formattedText
    }
    
    private func formatAsHeading(_ text: String, level: Int, options: TextExportOptions) -> String {
        let prefix = String(repeating: "#", count: level) + " "
        let lines = text.components(separatedBy: .newlines)
        let formattedLines = lines.map { line in
            line.isEmpty ? line : prefix + line
        }
        return formattedLines.joined(separator: options.lineEnding.value)
    }
    
    private func formatAsBold(_ text: String) -> String {
        return "**\(text)**"
    }
    
    private func formatAsItalic(_ text: String) -> String {
        return "*\(text)*"
    }
    
    private func formatAsUnderlined(_ text: String) -> String {
        return "_\(text)_"
    }
    
    private func formatAsBulletList(_ text: String, options: TextExportOptions) -> String {
        let lines = text.components(separatedBy: .newlines)
        let formattedLines = lines.map { line in
            line.isEmpty ? line : "• \(line)"
        }
        return formattedLines.joined(separator: options.lineEnding.value)
    }
    
    private func formatAsNumberedList(_ text: String, options: TextExportOptions) -> String {
        let lines = text.components(separatedBy: .newlines)
        let formattedLines = lines.enumerated().map { index, line in
            line.isEmpty ? line : "\(index + 1). \(line)"
        }
        return formattedLines.joined(separator: options.lineEnding.value)
    }
    
    private func formatAsBlockQuote(_ text: String, options: TextExportOptions) -> String {
        let lines = text.components(separatedBy: .newlines)
        let formattedLines = lines.map { line in
            line.isEmpty ? line : "> \(line)"
        }
        return formattedLines.joined(separator: options.lineEnding.value)
    }
    
    private func formatAsCode(_ text: String, options: TextExportOptions) -> String {
        if text.contains(options.lineEnding.value) {
            // Multi-line code block
            return "```" + options.lineEnding.value + text + options.lineEnding.value + "```"
        } else {
            // Inline code
            return "`\(text)`"
        }
    }
    
    private func cleanText(_ text: String, options: TextExportOptions) -> String {
        // Remove formatting characters and normalize line endings
        var cleanedText = text
        
        // Replace various line ending types with chosen format
        cleanedText = cleanedText.replacingOccurrences(of: "\r\n", with: "\n")
        cleanedText = cleanedText.replacingOccurrences(of: "\r", with: "\n")
        cleanedText = cleanedText.replacingOccurrences(of: "\n", with: options.lineEnding.value)
        
        // Remove excessive whitespace
        cleanedText = cleanedText.replacingOccurrences(
            of: "[ \t]+",
            with: " ",
            options: .regularExpression
        )
        
        // Remove form feed characters (page breaks)
        cleanedText = cleanedText.replacingOccurrences(of: "\u{0C}", with: "")
        
        return cleanedText
    }
    
    private func createDocumentHeader(from metadata: DocumentMetadata) -> String {
        var header = "=" + String(repeating: "=", count: 50) + "\n"
        
        if let title = metadata.title {
            header += "Title: \(title)\n"
        }
        
        if let author = metadata.author {
            header += "Author: \(author)\n"
        }
        
        header += "Translated by: \(metadata.creator)\n"
        
        if let sourceLanguage = metadata.sourceLanguage {
            header += "Source Language: \(sourceLanguage)\n"
        }
        
        if let targetLanguage = metadata.targetLanguage {
            header += "Target Language: \(targetLanguage)\n"
        }
        
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        header += "Translation Date: \(formatter.string(from: metadata.modificationDate))\n"
        
        header += "=" + String(repeating: "=", count: 50) + "\n"
        
        return header
    }
    
    private func createDocumentFooter(from metadata: DocumentMetadata, results: [TranslationResult]) -> String {
        var footer = "\n" + "-" + String(repeating: "-", count: 50) + "\n"
        
        footer += "Translation Statistics:\n"
        footer += "Total Chunks: \(results.count)\n"
        
        let totalTokens = results.reduce(0) { $0 + $1.tokenUsage.totalTokens }
        let totalCost = results.reduce(0.0) { $0 + $1.tokenUsage.estimatedCost }
        
        footer += "Total Tokens Used: \(totalTokens)\n"
        footer += "Estimated Cost: $\(String(format: "%.4f", totalCost))\n"
        
        footer += "Generated by: \(metadata.producer)\n"
        footer += "-" + String(repeating: "-", count: 50)
        
        return footer
    }
    
    private func createPageSeparator(options: TextExportOptions) -> String {
        let separator = options.preserveFormatting ?
            "\n" + String(repeating: "=", count: 20) + " NEW PAGE " + String(repeating: "=", count: 20) + "\n\n" :
            "\n\n"
        
        return separator
    }
    
    private func writeTextContent(_ content: String, to url: URL, options: TextExportOptions) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    // Use UTF-8 encoding for best compatibility
                    try content.write(to: url, atomically: true, encoding: .utf8)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

// MARK: - Extensions

extension TextExporter {
    /// Creates a quick text export with default options
    public func quickExport(
        _ document: AssembledDocument,
        to url: URL,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let defaultOptions = TextExportOptions()
        return try await exportToText(
            document,
            to: url,
            options: defaultOptions,
            progressHandler: progressHandler
        )
    }
    
    /// Exports plain text without any formatting
    public func exportPlainText(
        _ document: AssembledDocument,
        to url: URL,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let options = TextExportOptions(
            preserveFormatting: false,
            includePageBreaks: false,
            lineEnding: .unix
        )
        
        return try await exportToText(
            document,
            to: url,
            options: options,
            progressHandler: progressHandler
        )
    }
    
    /// Exports formatted text with Markdown-style formatting
    public func exportMarkdownText(
        _ document: AssembledDocument,
        to url: URL,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let options = TextExportOptions(
            preserveFormatting: true,
            includePageBreaks: true,
            lineEnding: .unix
        )
        
        return try await exportToText(
            document,
            to: url,
            options: options,
            progressHandler: progressHandler
        )
    }
    
    /// Estimates the file size of the exported text
    public func estimateFileSize(for document: AssembledDocument, options: TextExportOptions) -> Int {
        let baseTextSize = document.content.string.utf8.count
        
        // Add estimated overhead for formatting
        let formatOverhead = options.preserveFormatting ? Int(Double(baseTextSize) * 0.2) : 0
        
        // Add estimated header/footer size
        let metadataSize = options.preserveFormatting ? 500 : 0
        
        return baseTextSize + formatOverhead + metadataSize
    }
}