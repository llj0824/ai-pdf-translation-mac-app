import Foundation
import PDFKit

/// Export format options for translated documents
public enum ExportFormat: Equatable {
    case pdf(PDFExportOptions)
    case docx(DOCXExportOptions)
    case text(TextExportOptions)
}

/// PDF export configuration
public struct PDFExportOptions: Equatable {
    public let paperSize: PDFPaperSize
    public let margins: PDFMargins
    public let preserveOriginalLayout: Bool
    public let includeMetadata: Bool
    public let compressionQuality: PDFCompressionQuality
    
    public init(
        paperSize: PDFPaperSize = .a4,
        margins: PDFMargins = .standard,
        preserveOriginalLayout: Bool = true,
        includeMetadata: Bool = true,
        compressionQuality: PDFCompressionQuality = .medium
    ) {
        self.paperSize = paperSize
        self.margins = margins
        self.preserveOriginalLayout = preserveOriginalLayout
        self.includeMetadata = includeMetadata
        self.compressionQuality = compressionQuality
    }
}

/// DOCX export configuration
public struct DOCXExportOptions: Equatable {
    public let preserveFormatting: Bool
    public let includeComments: Bool
    public let pageLayout: DOCXPageLayout
    
    public init(
        preserveFormatting: Bool = true,
        includeComments: Bool = false,
        pageLayout: DOCXPageLayout = .portrait
    ) {
        self.preserveFormatting = preserveFormatting
        self.includeComments = includeComments
        self.pageLayout = pageLayout
    }
}

/// Text export configuration
public struct TextExportOptions: Equatable {
    public let preserveFormatting: Bool
    public let includePageBreaks: Bool
    public let lineEnding: TextLineEnding
    
    public init(
        preserveFormatting: Bool = false,
        includePageBreaks: Bool = true,
        lineEnding: TextLineEnding = .unix
    ) {
        self.preserveFormatting = preserveFormatting
        self.includePageBreaks = includePageBreaks
        self.lineEnding = lineEnding
    }
}

// MARK: - Supporting Types

public enum PDFPaperSize: String, CaseIterable, Equatable {
    case letter = "Letter"
    case a4 = "A4"
    case a3 = "A3"
    case legal = "Legal"
    case tabloid = "Tabloid"
    
    public var size: CGSize {
        switch self {
        case .letter:
            return CGSize(width: 612, height: 792) // 8.5" x 11"
        case .a4:
            return CGSize(width: 595, height: 842) // 210mm x 297mm
        case .a3:
            return CGSize(width: 842, height: 1191) // 297mm x 420mm
        case .legal:
            return CGSize(width: 612, height: 1008) // 8.5" x 14"
        case .tabloid:
            return CGSize(width: 792, height: 1224) // 11" x 17"
        }
    }
}

public struct PDFMargins: Equatable {
    public let top: CGFloat
    public let bottom: CGFloat
    public let left: CGFloat
    public let right: CGFloat
    
    public init(top: CGFloat, bottom: CGFloat, left: CGFloat, right: CGFloat) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
    }
    
    public static let standard = PDFMargins(top: 72, bottom: 72, left: 72, right: 72) // 1 inch
    public static let narrow = PDFMargins(top: 36, bottom: 36, left: 36, right: 36) // 0.5 inch
    public static let wide = PDFMargins(top: 108, bottom: 108, left: 108, right: 108) // 1.5 inch
}

public enum PDFCompressionQuality: String, CaseIterable, Equatable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    case lossless = "Lossless"
    
    public var value: Float {
        switch self {
        case .low: return 0.3
        case .medium: return 0.7
        case .high: return 0.9
        case .lossless: return 1.0
        }
    }
}

public enum DOCXPageLayout: String, CaseIterable, Equatable {
    case portrait = "Portrait"
    case landscape = "Landscape"
}

public enum TextLineEnding: String, CaseIterable, Equatable {
    case unix = "LF"
    case windows = "CRLF"
    case mac = "CR"
    
    public var value: String {
        switch self {
        case .unix: return "\n"
        case .windows: return "\r\n"
        case .mac: return "\r"
        }
    }
}

/// Assembled document ready for export
public struct AssembledDocument {
    public let content: NSAttributedString
    public let metadata: DocumentMetadata
    public let originalPageCount: Int
    public let translationResults: [TranslationResult]
    
    public init(
        content: NSAttributedString,
        metadata: DocumentMetadata,
        originalPageCount: Int,
        translationResults: [TranslationResult]
    ) {
        self.content = content
        self.metadata = metadata
        self.originalPageCount = originalPageCount
        self.translationResults = translationResults
    }
}

/// Document metadata for export
public struct DocumentMetadata {
    public let title: String?
    public let author: String?
    public let subject: String?
    public let creator: String
    public let producer: String
    public let creationDate: Date
    public let modificationDate: Date
    public let sourceLanguage: String?
    public let targetLanguage: String?
    
    public init(
        title: String? = nil,
        author: String? = nil,
        subject: String? = nil,
        creator: String = "PDF Translator",
        producer: String = "PDF Translator for macOS",
        creationDate: Date = Date(),
        modificationDate: Date = Date(),
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) {
        self.title = title
        self.author = author
        self.subject = subject
        self.creator = creator
        self.producer = producer
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
    }
}

/// Export progress callback
public struct ExportProgress {
    public let completedPages: Int
    public let totalPages: Int
    public let currentOperation: String
    public let estimatedTimeRemaining: TimeInterval?
    
    public var percentage: Double {
        guard totalPages > 0 else { return 0 }
        return Double(completedPages) / Double(totalPages)
    }
    
    public init(
        completedPages: Int,
        totalPages: Int,
        currentOperation: String,
        estimatedTimeRemaining: TimeInterval? = nil
    ) {
        self.completedPages = completedPages
        self.totalPages = totalPages
        self.currentOperation = currentOperation
        self.estimatedTimeRemaining = estimatedTimeRemaining
    }
}