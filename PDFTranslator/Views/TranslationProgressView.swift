import SwiftUI

/// A view that displays translation progress with cancellation capability
struct TranslationProgressView: View {
    @ObservedObject var viewModel: TranslationViewModel
    @State private var animationOffset: CGFloat = 0
    
    var body: some View {
        VStack(spacing: 24) {
            // Progress icon with animation
            progressIcon
                .onAppear {
                    startAnimation()
                }
                .onDisappear {
                    stopAnimation()
                }
            
            // Status and progress information
            progressInfo
            
            // Progress bar
            progressBar
            
            // Control buttons
            controlButtons
        }
        .padding(32)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(16)
        .shadow(radius: 4, x: 0, y: 2)
    }
    
    // MARK: - Progress Icon
    private var progressIcon: some View {
        ZStack {
            Circle()
                .stroke(Color.accentColor.opacity(0.2), lineWidth: 4)
                .frame(width: 80, height: 80)
            
            Circle()
                .trim(from: 0, to: CGFloat(viewModel.progress))
                .stroke(
                    Color.accentColor,
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .frame(width: 80, height: 80)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.5), value: viewModel.progress)
            
            Image(systemName: statusIcon)
                .font(.system(size: 24))
                .foregroundColor(.accentColor)
                .scaleEffect(viewModel.progress > 0 ? 1.0 : 0.8)
                .animation(.spring(response: 0.3), value: viewModel.progress)
        }
    }
    
    // MARK: - Progress Info
    private var progressInfo: some View {
        VStack(spacing: 8) {
            Text(viewModel.status.displayName)
                .font(.title2)
                .fontWeight(.medium)
                .foregroundColor(.primary)
            
            if viewModel.progress > 0 {
                Text("\(Int(viewModel.progress * 100))% Complete")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }
    }
    
    // MARK: - Progress Bar
    private var progressBar: some View {
        VStack(spacing: 8) {
            ProgressView(value: viewModel.progress)
                .progressViewStyle(LinearProgressViewStyle(tint: .accentColor))
                .scaleEffect(y: 2)
                .animation(.easeInOut(duration: 0.3), value: viewModel.progress)
            
            HStack {
                Text("0%")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("100%")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    // MARK: - Control Buttons
    private var controlButtons: some View {
        HStack(spacing: 16) {
            if viewModel.canCancelTranslation {
                Button("Cancel") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.cancelTranslation()
                    }
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            }
            
            if viewModel.status == .completed, let outputURL = viewModel.outputURL {
                Button("Show in Finder") {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: outputURL.deletingLastPathComponent().path)
                }
                .buttonStyle(.bordered)
                
                Button("Open File") {
                    NSWorkspace.shared.open(outputURL)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            
            if viewModel.status == .error || viewModel.status == .cancelled {
                Button("Try Again") {
                    if let pdfURL = viewModel.selectedPDFURL {
                        Task {
                            await viewModel.startTranslation(pdfURL: pdfURL)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                
                Button("Reset") {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        viewModel.reset()
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }
    
    // MARK: - Computed Properties
    private var statusIcon: String {
        switch viewModel.status {
        case .idle:
            return "doc.text"
        case .loading:
            return "doc.badge.gearshape"
        case .extracting:
            return "text.viewfinder"
        case .translating:
            return "globe.badge.chevron.backward"
        case .assembling:
            return "doc.badge.plus"
        case .completed:
            return "checkmark.circle.fill"
        case .cancelled:
            return "xmark.circle"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }
    
    // MARK: - Animation Methods
    private func startAnimation() {
        guard viewModel.status.isActive else { return }
        
        withAnimation(Animation.linear(duration: 2).repeatForever(autoreverses: false)) {
            animationOffset = 360
        }
    }
    
    private func stopAnimation() {
        withAnimation(.easeOut(duration: 0.3)) {
            animationOffset = 0
        }
    }
}

// MARK: - Preview
struct TranslationProgressView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            // Loading state
            TranslationProgressView(viewModel: {
                let vm = TranslationViewModel()
                vm.progress = 0.3
                vm.status = .translating
                vm.isTranslating = true
                return vm
            }())
            
            // Completed state
            TranslationProgressView(viewModel: {
                let vm = TranslationViewModel()
                vm.progress = 1.0
                vm.status = .completed
                vm.isTranslating = false
                vm.outputURL = URL(fileURLWithPath: "/tmp/test.pdf")
                return vm
            }())
            
            // Error state
            TranslationProgressView(viewModel: {
                let vm = TranslationViewModel()
                vm.progress = 0.5
                vm.status = .error
                vm.isTranslating = false
                vm.errorMessage = "Failed to connect to translation service"
                return vm
            }())
        }
        .padding()
        .frame(width: 500)
    }
}