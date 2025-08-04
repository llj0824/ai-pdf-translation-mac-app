import Foundation

/// Central manager for coordinating document export operations
@MainActor
public class ExportManager: ObservableObject {
    
    // MARK: - Properties
    
    @Published public var isExporting: Bool = false
    @Published public var exportProgress: ExportProgress?
    @Published public var lastExportError: ExportError?
    
    private let documentAssembler: DocumentAssemblerProtocol
    private let pdfExporter: PDFExporterProtocol
    private let docxExporter: DOCXExporterProtocol
    private let textExporter: TextExporterProtocol
    
    // MARK: - Initialization
    
    public init(
        documentAssembler: DocumentAssemblerProtocol = DocumentAssembler(),
        pdfExporter: PDFExporterProtocol = PDFExporter(),
        docxExporter: DOCXExporterProtocol = DOCXExporter(),
        textExporter: TextExporterProtocol = TextExporter()
    ) {
        self.documentAssembler = documentAssembler
        self.pdfExporter = pdfExporter
        self.docxExporter = docxExporter
        self.textExporter = textExporter
    }
    
    // MARK: - Public Methods
    
    /// Exports translation results in the specified format
    public func exportDocument(
        from results: [TranslationResult],
        to url: URL,
        format: ExportFormat,
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> URL {
        
        guard !isExporting else {
            throw ExportError.invalidFormat // Export already in progress
        }
        
        isExporting = true
        lastExportError = nil
        exportProgress = nil
        
        defer {
            isExporting = false
        }
        
        do {
            // Step 1: Assemble document
            exportProgress = ExportProgress(
                completedPages: 0,
                totalPages: results.count,
                currentOperation: "Assembling document..."
            )
            
            var assembledDocument = try await documentAssembler.assembleDocument(from: results)
            
            // Update metadata with language information
            if sourceLanguage != nil || targetLanguage != nil {
                assembledDocument = updateDocumentMetadata(
                    assembledDocument,
                    sourceLanguage: sourceLanguage,
                    targetLanguage: targetLanguage
                )
            }
            
            // Step 2: Export in requested format
            let progressHandler: (ExportProgress) -> Void = { progress in
                Task { @MainActor in
                    self.exportProgress = progress
                }
            }
            
            let exportedURL: URL
            
            switch format {
            case .pdf:
                exportedURL = try await pdfExporter.exportDocument(
                    assembledDocument,
                    to: url,
                    options: format,
                    progressHandler: progressHandler
                )
                
            case .docx:
                exportedURL = try await docxExporter.exportDocument(
                    assembledDocument,
                    to: url,
                    options: format,
                    progressHandler: progressHandler
                )
                
            case .text:
                exportedURL = try await textExporter.exportDocument(
                    assembledDocument,
                    to: url,
                    options: format,
                    progressHandler: progressHandler
                )
            }
            
            // Final progress update
            exportProgress = ExportProgress(
                completedPages: assembledDocument.originalPageCount,
                totalPages: assembledDocument.originalPageCount,
                currentOperation: "Export completed successfully"
            )
            
            return exportedURL
            
        } catch let error as ExportError {
            lastExportError = error
            throw error
        } catch {
            let exportError = ExportError.fileWriteError(error)
            lastExportError = exportError
            throw exportError
        }
    }
    
    /// Validates that all chunks are present before export
    public func validateTranslationCompleteness(_ results: [TranslationResult]) -> [Int] {
        return documentAssembler.validateCompleteness(of: results)
    }
    
    /// Cancels the current export operation
    public func cancelExport() {
        // Note: Actual cancellation implementation would require Task cancellation
        // This is a placeholder for the cancellation mechanism
        if isExporting {
            isExporting = false
            exportProgress = ExportProgress(
                completedPages: 0,
                totalPages: 1,
                currentOperation: "Export cancelled"
            )
        }
    }
    
    /// Gets available export formats
    public func getAvailableFormats() -> [ExportFormat] {
        return [
            .pdf(PDFExportOptions()),
            .docx(DOCXExportOptions()),
            .text(TextExportOptions())
        ]
    }
    
    /// Estimates export file size for the given format
    public func estimateExportSize(
        for results: [TranslationResult],
        format: ExportFormat
    ) async throws -> Int {
        
        let assembledDocument = try await documentAssembler.assembleDocument(from: results)
        
        switch format {
        case let .pdf(options):
            // Rough PDF size estimation (actual implementation in PDFExporter)
            let pageCount = (pdfExporter as? PDFExporter)?.estimatePageCount(
                for: assembledDocument,
                options: options
            ) ?? assembledDocument.originalPageCount
            
            return pageCount * 50000 // ~50KB per page estimate
            
        case .docx:
            // RTF/DOCX size estimation
            let textSize = assembledDocument.content.string.utf8.count
            return Int(Double(textSize) * 1.5) // 1.5x for RTF formatting overhead
            
        case let .text(options):
            return (textExporter as? TextExporter)?.estimateFileSize(
                for: assembledDocument,
                options: options
            ) ?? assembledDocument.content.string.utf8.count
        }
    }
    
    // MARK: - Private Methods
    
    private func updateDocumentMetadata(
        _ document: AssembledDocument,
        sourceLanguage: String?,
        targetLanguage: String?
    ) -> AssembledDocument {
        
        let updatedMetadata = DocumentMetadata(
            title: document.metadata.title,
            author: document.metadata.author,
            subject: document.metadata.subject,
            creator: document.metadata.creator,
            producer: document.metadata.producer,
            creationDate: document.metadata.creationDate,
            modificationDate: document.metadata.modificationDate,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
        
        return AssembledDocument(
            content: document.content,
            metadata: updatedMetadata,
            originalPageCount: document.originalPageCount,
            translationResults: document.translationResults
        )
    }
}

// MARK: - Convenience Methods

extension ExportManager {
    
    /// Quick PDF export with default settings
    public func exportToPDF(
        from results: [TranslationResult],
        to url: URL,
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> URL {
        let format = ExportFormat.pdf(PDFExportOptions())
        return try await exportDocument(
            from: results,
            to: url,
            format: format,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
    }
    
    /// Quick text export with default settings
    public func exportToText(
        from results: [TranslationResult],
        to url: URL,
        preserveFormatting: Bool = true,
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> URL {
        let options = TextExportOptions(preserveFormatting: preserveFormatting)
        let format = ExportFormat.text(options)
        return try await exportDocument(
            from: results,
            to: url,
            format: format,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
    }
    
    /// Quick batch export to multiple formats
    public func exportToAllFormats(
        from results: [TranslationResult],
        toDirectory directoryURL: URL,
        baseFileName: String,
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> [ExportFormat: URL] {
        
        var exportedFiles: [ExportFormat: URL] = [:]
        
        // Export to PDF
        let pdfURL = directoryURL.appendingPathComponent("\(baseFileName).pdf")
        let pdfFormat = ExportFormat.pdf(PDFExportOptions())
        exportedFiles[pdfFormat] = try await exportDocument(
            from: results,
            to: pdfURL,
            format: pdfFormat,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
        
        // Export to DOCX (RTF)
        let docxURL = directoryURL.appendingPathComponent("\(baseFileName).rtf")
        let docxFormat = ExportFormat.docx(DOCXExportOptions())
        exportedFiles[docxFormat] = try await exportDocument(
            from: results,
            to: docxURL,
            format: docxFormat,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
        
        // Export to Text
        let textURL = directoryURL.appendingPathComponent("\(baseFileName).txt")
        let textFormat = ExportFormat.text(TextExportOptions())
        exportedFiles[textFormat] = try await exportDocument(
            from: results,
            to: textURL,
            format: textFormat,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
        
        return exportedFiles
    }
}