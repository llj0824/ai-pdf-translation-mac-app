import Foundation

/// Protocol for assembling translation results into a cohesive document
public protocol DocumentAssemblerProtocol {
    /// Assembles translation results into a single document with preserved formatting
    /// - Parameter results: Array of translation results sorted by chunk index
    /// - Returns: Assembled document ready for export
    func assembleDocument(from results: [TranslationResult]) async throws -> AssembledDocument
    
    /// Validates that translation results are complete and properly ordered
    /// - Parameter results: Array of translation results to validate
    /// - Returns: Array of missing chunk indices (empty if all present)
    func validateCompleteness(of results: [TranslationResult]) -> [Int]
}

/// Protocol for exporting documents to various formats
public protocol DocumentExporterProtocol {
    /// The format this exporter handles
    var supportedFormat: ExportFormat { get }
    
    /// Exports an assembled document to the specified URL
    /// - Parameters:
    ///   - document: The assembled document to export
    ///   - url: The destination URL for the exported file
    ///   - options: Format-specific export options
    ///   - progressHandler: Optional callback for progress updates
    /// - Returns: URL of the exported file
    func exportDocument(
        _ document: AssembledDocument,
        to url: URL,
        options: ExportFormat,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL
}

/// Protocol for PDF-specific export functionality
public protocol PDFExporterProtocol: DocumentExporterProtocol {
    /// Exports document as PDF with specific options
    /// - Parameters:
    ///   - document: The assembled document to export
    ///   - url: The destination URL for the PDF file
    ///   - options: PDF-specific export options
    ///   - progressHandler: Optional callback for progress updates
    /// - Returns: URL of the exported PDF file
    func exportToPDF(
        _ document: AssembledDocument,
        to url: URL,
        options: PDFExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL
}

/// Protocol for DOCX-specific export functionality
public protocol DOCXExporterProtocol: DocumentExporterProtocol {
    /// Exports document as DOCX with specific options
    /// - Parameters:
    ///   - document: The assembled document to export
    ///   - url: The destination URL for the DOCX file
    ///   - options: DOCX-specific export options
    ///   - progressHandler: Optional callback for progress updates
    /// - Returns: URL of the exported DOCX file
    func exportToDOCX(
        _ document: AssembledDocument,
        to url: URL,
        options: DOCXExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL
}

/// Protocol for text-specific export functionality
public protocol TextExporterProtocol: DocumentExporterProtocol {
    /// Exports document as plain text with specific options
    /// - Parameters:
    ///   - document: The assembled document to export
    ///   - url: The destination URL for the text file
    ///   - options: Text-specific export options
    ///   - progressHandler: Optional callback for progress updates
    /// - Returns: URL of the exported text file
    func exportToText(
        _ document: AssembledDocument,
        to url: URL,
        options: TextExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL
}

/// Errors that can occur during export operations
public enum ExportError: LocalizedError {
    case invalidFormat
    case unsupportedFormat
    case fileWriteError(Error)
    case incompleteTranslation([Int]) // missing chunk indices
    case memoryError
    case corruptedDocument
    case invalidDestination
    
    public var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Invalid export format specified"
        case .unsupportedFormat:
            return "Export format not supported"
        case .fileWriteError(let error):
            return "Failed to write file: \(error.localizedDescription)"
        case .incompleteTranslation(let missing):
            return "Missing translation chunks: \(missing.map(String.init).joined(separator: ", "))"
        case .memoryError:
            return "Insufficient memory to complete export"
        case .corruptedDocument:
            return "Document appears to be corrupted"
        case .invalidDestination:
            return "Invalid destination URL"
        }
    }
    
    public var recoverySuggestion: String? {
        switch self {
        case .invalidFormat, .unsupportedFormat:
            return "Please select a supported export format (PDF, DOCX, or Text)"
        case .fileWriteError:
            return "Check file permissions and available disk space"
        case .incompleteTranslation:
            return "Please ensure all document chunks have been translated before exporting"
        case .memoryError:
            return "Try closing other applications or export smaller documents"
        case .corruptedDocument:
            return "Try re-translating the document or check the original PDF"
        case .invalidDestination:
            return "Please choose a valid location to save the exported file"
        }
    }
}