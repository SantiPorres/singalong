import AppKit
import SwiftUI

final class OverlayModel: ObservableObject {
    @Published var current: String = ""
    @Published var next: String = ""
    @Published var caption: String = ""
    @Published var fontSize: CGFloat = 30
    @Published var showNext: Bool = true
    @Published var dimmed: Bool = false

    var isEmpty: Bool { current.isEmpty && caption.isEmpty }
}

struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack(spacing: 4) {
            if !model.current.isEmpty {
                Text(model.current)
                    .font(.system(size: model.fontSize, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .id(model.current)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if model.showNext && !model.next.isEmpty {
                Text(model.next)
                    .font(.system(size: model.fontSize * 0.6, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
            }
            if !model.caption.isEmpty {
                Text(model.caption)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .shadow(color: .black.opacity(0.8), radius: 3, x: 0, y: 1)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(model.isEmpty ? 0 : 0.55))
        )
        .opacity(model.dimmed ? 0.45 : 1)
        .animation(.easeOut(duration: 0.25), value: model.current)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Borderless, click-through panel that floats above all windows (including full-screen apps).
final class OverlayPanel: NSPanel {
    init(model: OverlayModel) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 900, height: 160),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        let host = NSHostingView(rootView: OverlayView(model: model))
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Places the panel centred at the top of the main screen, just below the menu bar / notch.
    func reposition(fontSize: CGFloat) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let width = min(vf.width * 0.8, 1200)
        let height = fontSize * 3.4 + 50
        let frame = NSRect(x: vf.midX - width / 2, y: vf.maxY - height - 4, width: width, height: height)
        if frame != self.frame { setFrame(frame, display: true) }
    }
}
