import SwiftUI

/// `strokeBorder` exists on `InsettableShape`, and `AnyShape` does not conform to it.
/// This view keeps the concrete shape so the specular edge stays inset.
private struct GlassStroke<S: ShapeStyle>: View {
    var cornerRadius: CGFloat
    var followsContainer: Bool
    var lineWidth: CGFloat
    var style: S

    var body: some View {
        if followsContainer {
            ContainerRelativeShape()
                .strokeBorder(style, lineWidth: lineWidth)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(style, lineWidth: lineWidth)
        }
    }
}

struct SpecularBorder: View {
    var cornerRadius: CGFloat = 26
    var followsContainer: Bool = false
    var lineWidth: CGFloat = 0.6
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GlassStroke(
            cornerRadius: cornerRadius,
            followsContainer: followsContainer,
            lineWidth: lineWidth,
            style: LinearGradient(
                colors: [
                    Color.white.opacity(colorScheme == .dark ? 0.28 : 0.55),
                    Color.white.opacity(colorScheme == .dark ? 0.04 : 0.10),
                    Color.white.opacity(colorScheme == .dark ? 0.12 : 0.22)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .allowsHitTesting(false)
    }
}

struct LiquidGlassPanel: ViewModifier {
    var cornerRadius: CGFloat = 26
    var pulseToken: Int
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovered = false
    @State private var pulseGlow = 0.0

    func body(content: Content) -> some View {
        content
            .background { plate }
            .overlay {
                // System glass already draws an edge on macOS 26; only stroke the fallback plate.
                if !usesSystemGlass {
                    SpecularBorder(cornerRadius: cornerRadius, lineWidth: hovered ? 0.75 : 0.55)
                        .opacity(0.85 + 0.15 * pulseGlow)
                }
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.10),
                radius: hovered ? 18 : 14,
                y: hovered ? 8 : 6
            )
            .onHover { hovering in
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                    hovered = hovering
                }
            }
            .onChange(of: pulseToken) { _, _ in
                withAnimation(.easeOut(duration: 0.16)) { pulseGlow = 1 }
                withAnimation(.easeInOut(duration: 0.9).delay(0.16)) { pulseGlow = 0 }
            }
    }

    private var usesSystemGlass: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    @ViewBuilder
    private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            shape
                .fill(Color.clear)
                .glassEffect(.regular.interactive(true), in: shape)
        } else {
            shape
                .fill(.ultraThinMaterial)
                .overlay {
                    shape.fill(Color.white.opacity(colorScheme == .dark ? 0.03 : 0.16))
                }
        }
    }
}

extension View {
    func liquidGlassPanel(cornerRadius: CGFloat = 26, pulseToken: Int) -> some View {
        modifier(LiquidGlassPanel(cornerRadius: cornerRadius, pulseToken: pulseToken))
    }

    @ViewBuilder
    func commandShortcut(_ key: KeyEquivalent?) -> some View {
        if let key {
            keyboardShortcut(key, modifiers: .command)
        } else {
            self
        }
    }
}

struct GlassIconButton<Label: View>: View {
    var accessibilityLabel: String
    var shortcut: KeyEquivalent? = nil
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        if #available(macOS 26, *) {
            Button(action: action, label: label)
                .buttonStyle(.glass)
                .commandShortcut(shortcut)
                .accessibilityLabel(accessibilityLabel)
        } else {
            Button(action: action, label: label)
                .buttonStyle(.plain)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6)
                }
                .commandShortcut(shortcut)
                .accessibilityLabel(accessibilityLabel)
        }
    }
}
