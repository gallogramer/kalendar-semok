import SwiftUI

/// Свайп влево по карточке съёмки: открывается красная кнопка «Удалить»,
/// длинный свайп до конца удаляет сразу (как в «Почте»).
struct SwipeToDelete: ViewModifier {
    let shoot: Shoot
    /// высота кнопки: nil — во всю карточку, иначе только верхний блок
    var buttonHeight: CGFloat? = nil
    @EnvironmentObject var store: Store
    @State private var offset: CGFloat = 0
    @State private var open = false
    @State private var width: CGFloat = 300
    @State private var horizontal: Bool?
    @State private var gone = false

    private let button: CGFloat = 84

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .allowsHitTesting(!open)
            .overlay {
                // карточка сдвинута — тап по ней просто закрывает кнопку
                if open { Color.clear.contentShape(Rectangle()).offset(x: offset).onTapGesture { close() } }
            }
            // кнопка ровно по высоте карточки и растёт вместе со свайпом
            .background(alignment: buttonHeight == nil ? .trailing : .topTrailing) {
                if offset < 0 {
                    Button(role: .destructive) { remove() } label: {
                        ViewThatFits(in: .vertical) {
                            VStack(spacing: 2) {
                                Image(systemName: "trash.fill").font(.body.weight(.semibold))
                                Text("Удалить").font(.caption2.weight(.semibold)).fixedSize()
                            }
                            Image(systemName: "trash.fill").font(.callout.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(width: max(-offset - 6, 0))
                        .frame(maxHeight: buttonHeight ?? .infinity)
                        .background(Color.red, in: .rect(cornerRadius: 14, style: .continuous))
                        .clipped()
                    }
                    .buttonStyle(.plain)
                }
            }
        .opacity(gone ? 0 : 1)
        .onAppear {
            // для снимка экрана: карточки показаны с открытой кнопкой
            if UserDefaults.standard.bool(forKey: "demoSwipe") {
                offset = -button; open = true
            }
        }
        .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width } })
        .simultaneousGesture(
            DragGesture(minimumDistance: 14)
                .onChanged { v in
                    if horizontal == nil { horizontal = abs(v.translation.width) > abs(v.translation.height) * 1.3 }
                    guard horizontal == true else { return }
                    let base: CGFloat = open ? -button : 0
                    offset = min(0, base + v.translation.width)
                }
                .onEnded { v in
                    defer { horizontal = nil }
                    guard horizontal == true else { return }
                    let base: CGFloat = open ? -button : 0
                    let end = base + v.predictedEndTranslation.width
                    if end < -width * 0.65 {
                        remove()
                    } else if end < -button / 2 {
                        withAnimation(.snappy) { offset = -button; open = true }
                    } else {
                        close()
                    }
                }
        )
    }

    private func close() { withAnimation(.snappy) { offset = 0; open = false } }

    private func remove() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        withAnimation(.easeIn(duration: 0.2)) { offset = -width; gone = true }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            await store.delete(shoot.id)
        }
    }
}

extension View {
    func swipeToDelete(_ shoot: Shoot, buttonHeight: CGFloat? = nil) -> some View {
        modifier(SwipeToDelete(shoot: shoot, buttonHeight: buttonHeight))
    }
}
