import AppKit
import SwiftUI

/// MenuBarExtra paints an opaque panel. Clearing it lets the glass material sample the desktop.
struct WindowClearer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        ClearWindowView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? ClearWindowView)?.clearWindow()
    }
}

private final class ClearWindowView: NSView {
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        clearWindow()
    }

    func clearWindow() {
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.hasShadow = true
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
    }
}
