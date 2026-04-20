import SwiftUI

/// Custom swipe-to-delete for rows inside a non-List ScrollView. Swipe the
/// content leftward to reveal a red Delete button; tap deletes. Tap the
/// content or swipe right to close the action.
///
/// DragGesture uses a modest minimumDistance so intra-row button/tap taps
/// still fire normally.
struct SwipeableRow<Content: View>: View {
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offset: CGFloat = 0       // committed offset after end
    @State private var dragging: CGFloat = 0     // live delta while dragging

    private let actionWidth: CGFloat = 80
    private let openThreshold: CGFloat = -40     // must swipe past this to open
    private let closeThreshold: CGFloat = 40     // or past this to close once open

    private var total: CGFloat { offset + dragging }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Delete button peeks in from the right.
            Button {
                withAnimation(.spring(duration: 0.25)) {
                    offset = 0
                    dragging = 0
                }
                onDelete()
            } label: {
                Image(systemName: "trash.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: actionWidth)
                    .frame(maxHeight: .infinity)
                    .background(Color.red)
            }
            .buttonStyle(.plain)
            .opacity(min(1, abs(total) / actionWidth))

            // Row content slides left over the delete button.
            content()
                .background(Theme.background)
                .offset(x: total)
                .gesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .local)
                        .onChanged { value in
                            let dx = value.translation.width
                            // Allow horizontal drag only; vertical drags (scroll)
                            // shouldn't hijack the row.
                            guard abs(dx) > abs(value.translation.height) else {
                                dragging = 0
                                return
                            }
                            if offset == 0 {
                                dragging = min(0, dx)                         // left only when closed
                            } else {
                                dragging = max(0, min(dx, actionWidth))       // right only when open
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.spring(duration: 0.25)) {
                                if offset == 0 {
                                    offset = (dragging < openThreshold) ? -actionWidth : 0
                                } else {
                                    offset = (dragging > closeThreshold) ? 0 : -actionWidth
                                }
                                dragging = 0
                            }
                        }
                )
        }
        .clipped()
    }
}
