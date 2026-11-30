import AppKit
import SwiftUI

struct MeetingSplitView<Notes: View, Inspector: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragOffset: CGFloat = 0

    let inspectorIsOpen: Bool
    @Binding var preferredInspectorWidth: CGFloat?
    @ViewBuilder let notes: () -> Notes
    @ViewBuilder let inspector: () -> Inspector

    private let dividerWidth: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            let maximum = min(635, max(0, geometry.size.width - dividerWidth - 345))
            let limits = min(273, maximum)...maximum
            let preferred = preferredInspectorWidth ?? (geometry.size.width - dividerWidth) / 2
            let restingWidth = clamp(preferred, to: limits)
            let width = clamp(restingWidth - dragOffset, to: limits)

            HStack(spacing: 0) {
                notes()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 0) {
                    divider(width: width, restingWidth: restingWidth, limits: limits)
                    inspector()
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                }
                // Retain the inspector's layout while its viewport slides closed.
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: inspectorIsOpen ? width + dividerWidth : 0, alignment: .leading)
                .clipped()
                .contentShape(Rectangle())
                .opacity(inspectorIsOpen ? 1 : 0)
                .allowsHitTesting(inspectorIsOpen)
                .accessibilityHidden(!inspectorIsOpen)
                .disabled(!inspectorIsOpen)
            }
            .animation(reduceMotion ? nil : WorkspaceMotion.panel, value: inspectorIsOpen)
        }
    }

    private func divider(width: CGFloat, restingWidth: CGFloat, limits: ClosedRange<CGFloat>) -> some View {
        Rectangle()
            .fill(.clear)
            .frame(width: dividerWidth)
            .frame(maxHeight: .infinity)
            .overlay {
                Rectangle()
                    .fill(CoastalTheme.separator)
                    .frame(width: 1)
            }
            .overlay {
                Capsule()
                    .fill(CoastalTheme.faintText.opacity(0.55))
                    .frame(width: 2, height: 24)
            }
            .background {
                if inspectorIsOpen {
                    ResizeCursor()
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($dragOffset) { value, offset, _ in
                        offset = value.translation.width
                    }
                    .onEnded { value in
                        resize(to: restingWidth - value.translation.width, limits: limits)
                    }
            )
            .focusable()
            .onKeyPress(.leftArrow) {
                resize(to: width + 24, limits: limits)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                resize(to: width - 24, limits: limits)
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Largura do painel lateral")
            .accessibilityValue("\(Int(width)) pontos")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: resize(to: width + 24, limits: limits)
                case .decrement: resize(to: width - 24, limits: limits)
                @unknown default: break
                }
            }
            .help("Arraste ou use as setas para ajustar a largura do painel lateral")
    }

    private func resize(to width: CGFloat, limits: ClosedRange<CGFloat>) {
        preferredInspectorWidth = clamp(width, to: limits)
    }

    private func clamp(_ width: CGFloat, to limits: ClosedRange<CGFloat>) -> CGFloat {
        min(max(width, limits.lowerBound), limits.upperBound)
    }
}

private struct ResizeCursor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { CursorView() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class CursorView: NSView {
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
