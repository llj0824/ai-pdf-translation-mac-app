import SwiftUI

/// A notification model for displaying messages to the user
struct NotificationModel: Identifiable, Equatable {
    let id = UUID()
    let type: NotificationType
    let title: String
    let message: String
    let duration: TimeInterval
    
    init(type: NotificationType, title: String, message: String, duration: TimeInterval = 4.0) {
        self.type = type
        self.title = title
        self.message = message
        self.duration = duration
    }
}

/// Types of notifications
enum NotificationType {
    case success
    case warning
    case error
    case info
    
    var color: Color {
        switch self {
        case .success:
            return .green
        case .warning:
            return .orange
        case .error:
            return .red
        case .info:
            return .blue
        }
    }
    
    var icon: String {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.circle.fill"
        case .info:
            return "info.circle.fill"
        }
    }
}

/// A view that displays notifications as toast messages
struct NotificationView: View {
    @Binding var notification: NotificationModel?
    @State private var isVisible = false
    
    var body: some View {
        VStack {
            Spacer()
            
            if let notification = notification {
                notificationContent(notification)
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .bottom).combined(with: .opacity)
                    ))
                    .onAppear {
                        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                            isVisible = true
                        }
                    }
                    .onDisappear {
                        isVisible = false
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(notification != nil)
    }
    
    private func notificationContent(_ notification: NotificationModel) -> some View {
        HStack(spacing: 12) {
            // Icon
            Image(systemName: notification.type.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(notification.type.color)
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(notification.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if !notification.message.isEmpty {
                    Text(notification.message)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(3)
                }
            }
            
            Spacer()
            
            // Dismiss button
            Button {
                withAnimation(.easeInOut(duration: 0.3)) {
                    self.notification = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .padding(4)
            .background(Color.clear)
            .hoverEffect()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(notification.type.color.opacity(0.3), lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .frame(maxWidth: 400)
        .scaleEffect(isVisible ? 1.0 : 0.9)
        .opacity(isVisible ? 1.0 : 0.0)
    }
}

// MARK: - Convenience Extensions
extension NotificationModel {
    static func success(title: String, message: String = "") -> NotificationModel {
        NotificationModel(type: .success, title: title, message: message)
    }
    
    static func warning(title: String, message: String = "") -> NotificationModel {
        NotificationModel(type: .warning, title: title, message: message)
    }
    
    static func error(title: String, message: String = "") -> NotificationModel {
        NotificationModel(type: .error, title: title, message: message)
    }
    
    static func info(title: String, message: String = "") -> NotificationModel {
        NotificationModel(type: .info, title: title, message: message)
    }
}

// MARK: - Preview
struct NotificationView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            // Success notification
            NotificationView(notification: .constant(
                NotificationModel.success(
                    title: "Translation Complete",
                    message: "Your PDF has been successfully translated to Spanish."
                )
            ))
            
            // Warning notification
            NotificationView(notification: .constant(
                NotificationModel.warning(
                    title: "Large File Detected",
                    message: "This PDF is quite large and may take several minutes to translate."
                )
            ))
            
            // Error notification
            NotificationView(notification: .constant(
                NotificationModel.error(
                    title: "Translation Failed",
                    message: "Unable to connect to the translation service. Please check your internet connection and API key."
                )
            ))
            
            // Info notification
            NotificationView(notification: .constant(
                NotificationModel.info(
                    title: "New Feature Available",
                    message: "You can now translate to 20 different languages!"
                )
            ))
        }
        .frame(width: 500, height: 800)
        .background(Color(.windowBackgroundColor))
    }
}