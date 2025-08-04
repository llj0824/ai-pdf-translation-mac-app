import SwiftUI
import UniformTypeIdentifiers

/// A view that provides drag-and-drop functionality for PDF files
struct DropZoneView: View {
    let onFileDropped: (URL) -> Void
    let isEnabled: Bool
    
    @State private var isDragOver = false
    @State private var isHovered = false
    
    var body: some View {
        VStack(spacing: 20) {
            // Drop zone icon
            Image(systemName: isDragOver ? "doc.fill.badge.plus" : "doc.badge.plus")
                .font(.system(size: 64))
                .foregroundColor(iconColor)
                .scaleEffect(isDragOver ? 1.1 : 1.0)
                .animation(.spring(response: 0.3), value: isDragOver)
            
            // Main instruction text
            VStack(spacing: 8) {
                Text(isDragOver ? "Drop PDF file here" : "Drag & drop a PDF file")
                    .font(.title2)
                    .fontWeight(.medium)
                    .foregroundColor(textColor)
                
                Text("or click to select a file")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            // File format info
            HStack(spacing: 4) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text("Supports PDF files up to 100MB")
                    .font(.caption)
            }
            .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: 200)
        .background(backgroundColor)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
        )
        .cornerRadius(12)
        .scaleEffect(isHovered && isEnabled ? 1.02 : 1.0)
        .animation(.easeInOut(duration: 0.2), value: isHovered)
        .onHover { hovering in
            if isEnabled {
                isHovered = hovering
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDragOver) { providers in
            handleDrop(providers: providers)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1.0 : 0.6)
    }
    
    // MARK: - Computed Properties
    private var backgroundColor: Color {
        if !isEnabled {
            return Color(.controlBackgroundColor).opacity(0.5)
        } else if isDragOver {
            return Color.accentColor.opacity(0.1)
        } else if isHovered {
            return Color(.controlBackgroundColor)
        } else {
            return Color(.controlBackgroundColor).opacity(0.8)
        }
    }
    
    private var borderColor: Color {
        if !isEnabled {
            return Color.secondary.opacity(0.3)
        } else if isDragOver {
            return Color.accentColor
        } else if isHovered {
            return Color.accentColor.opacity(0.6)
        } else {
            return Color.secondary.opacity(0.5)
        }
    }
    
    private var iconColor: Color {
        if !isEnabled {
            return Color.secondary.opacity(0.5)
        } else if isDragOver {
            return Color.accentColor
        } else {
            return Color.accentColor.opacity(0.8)
        }
    }
    
    private var textColor: Color {
        if !isEnabled {
            return Color.secondary.opacity(0.5)
        } else {
            return Color.primary
        }
    }
    
    // MARK: - Helper Methods
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard isEnabled else { return false }
        
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { (item, error) in
                    DispatchQueue.main.async {
                        if let data = item as? Data,
                           let url = URL(dataRepresentation: data, relativeTo: nil) {
                            handleFileURL(url)
                        } else if let url = item as? URL {
                            handleFileURL(url)
                        }
                    }
                }
                return true
            }
        }
        return false
    }
    
    private func handleFileURL(_ url: URL) {
        // Verify it's a PDF file
        guard url.pathExtension.lowercased() == "pdf" else {
            // Could show an error notification here
            return
        }
        
        // Check file size (100MB limit)
        do {
            let resources = try url.resourceValues(forKeys: [.fileSizeKey])
            if let fileSize = resources.fileSize {
                let maxSize = 100 * 1024 * 1024 // 100MB in bytes
                guard fileSize <= maxSize else {
                    // Could show a file too large error here
                    return
                }
            }
        } catch {
            // Could show an error reading file properties
            return
        }
        
        // Security scope for sandboxed apps
        guard url.startAccessingSecurityScopedResource() else {
            return
        }
        
        defer {
            url.stopAccessingSecurityScopedResource()
        }
        
        onFileDropped(url)
    }
}

// MARK: - Preview
struct DropZoneView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            DropZoneView(
                onFileDropped: { url in
                    print("File dropped: \(url)")
                },
                isEnabled: true
            )
            .frame(height: 200)
            
            DropZoneView(
                onFileDropped: { url in
                    print("File dropped: \(url)")
                },
                isEnabled: false
            )
            .frame(height: 200)
        }
        .padding()
    }
}