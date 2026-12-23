import SwiftUI

/// "My Art" gallery overlay: a grid of finished colorings (from ArtStore). Tap a
/// piece to view it big; long-press to delete — which asks for confirmation first, so a
/// stray long-press can't erase a treasured picture. Tapping the backdrop or ✕ closes.
struct MyArtView: View {
    @EnvironmentObject var app: AppState
    let onClose: () -> Void

    @State private var pieces: [(piece: ArtStore.Piece, image: UIImage)] = []
    @State private var zoom: UIImage? = nil
    @State private var pendingDelete: String? = nil   // id awaiting a delete confirmation
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 16), count: 4)

    var body: some View {
        ZStack {
            ScrimBackdrop(onTap: onClose)

            VStack(spacing: 6) {
                Text("My Art")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text(pieces.isEmpty
                     ? "Finish a coloring page to see it here!"
                     : "You've made \(pieces.count) picture\(pieces.count == 1 ? "" : "s")!")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.bottom, 10)

                if pieces.isEmpty {
                    // Centered, balanced empty state so Pip doesn't float in a big void.
                    VStack(spacing: 14) {
                        Spacer(minLength: 0)
                        Pip(size: 104, mood: .happy)
                        Text("Your masterpieces will live here!")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.inkMuted)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 260)
                } else {
                    ScrollView {
                        LazyVGrid(columns: cols, spacing: 16) {
                            ForEach(pieces, id: \.piece.id) { item in
                                Image(uiImage: item.image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.accent.opacity(0.35), lineWidth: 2))
                                    .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
                                    .onTapGesture { Sound.shared.play(.tap); zoom = item.image }
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            Sound.shared.play(.tap); pendingDelete = item.piece.id
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .accessibilityLabel("Saved picture")
                                    .accessibilityHint("Double tap to view. Touch and hold to delete.")
                            }
                        }
                        .padding(6)
                    }
                    .frame(maxHeight: 430)
                }
            }
            .padding(.vertical, 28).padding(.horizontal, 36)
            .frame(maxWidth: 780)
            .background(RoundedRectangle(cornerRadius: 36).fill(Color.white))
            .shadow(color: .black.opacity(0.35), radius: 40, y: 30)
            .overlay(alignment: .topTrailing) {
                RoundButton(glyph: "✕", diameter: 44, fontSize: 20, accLabel: "Close") { onClose() }
                    .padding(16)
            }
            .padding(40)

            if let z = zoom {
                Color.black.opacity(0.7).ignoresSafeArea()
                    .onTapGesture { zoom = nil }
                Image(uiImage: z)
                    .resizable().aspectRatio(contentMode: .fit)
                    .padding(40)
                    .onTapGesture { zoom = nil }
                    .accessibilityLabel("Saved picture, full screen. Tap to close.")
            }

            if pendingDelete != nil { deleteConfirm.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.2), value: pendingDelete)
        .onAppear { pieces = ArtStore.shared.load() }
    }

    // Kid-safe confirm so a stray long-press can't erase a treasured picture (mirrors
    // the coloring screen's "Start over?" sheet).
    private var deleteConfirm: some View {
        ZStack {
            ScrimBackdrop(dim: 0.4, onTap: { pendingDelete = nil })
            VStack(spacing: 12) {
                Pip(size: 76, mood: .wow)
                Text("Delete this picture?")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text("It will be gone for good.")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.bottom, 6)
                HStack(spacing: 14) {
                    BigButton(title: "Keep it", solid: true) {
                        Sound.shared.play(.tap); pendingDelete = nil
                    }
                    BigButton(title: "Delete it", solid: false) {
                        if let id = pendingDelete { delete(id) }
                        pendingDelete = nil
                    }
                }
            }
            .padding(.vertical, 28).padding(.horizontal, 44)
            .background(RoundedRectangle(cornerRadius: 32).fill(Color.white))
            .shadow(color: .black.opacity(0.3), radius: 30, y: 20)
        }
    }

    private func delete(_ id: String) {
        ArtStore.shared.delete(id: id)
        pieces = ArtStore.shared.load()
        app.artVersion += 1   // bump so the Home "My Art" count refreshes after an in-gallery delete
        Sound.shared.play(.tap); Haptics.light()
    }
}
