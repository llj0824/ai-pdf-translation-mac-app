import SwiftUI

/// Main app entry point for PDF Translator
@main
struct PDFTranslatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            
            CommandGroup(replacing: .newItem) {
                Button("Open PDF...") {
                    // This will be handled by the ContentView's file picker
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            
            CommandGroup(after: .newItem) {
                Divider()
                
                Button("Settings...") {
                    // This will be handled by opening the settings sheet
                    NotificationCenter.default.post(name: .showSettings, object: nil)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let showSettings = Notification.Name("showSettings")
}