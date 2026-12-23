import SwiftUI
import PhotosUI

struct HomeView: View {
    @EnvironmentObject var app: AppState
    @State private var filter = "all"
    @State private var photoItem: PhotosPickerItem?

    private let cols = [GridItem(.adaptive(minimum: 196), spacing: 20)]

    private var shown: [ColoringPage] {
        switch filter {
        case "all": return PAGES
        case "mine": return app.userPages
        default: return PAGES.filter { $0.theme == filter }
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            header
            themeBar
            ScrollView {
                LazyVGrid(columns: cols, spacing: 20) {
                    CreateCard { app.startCreator() }
                    AddCard(item: $photoItem)
                    ForEach(shown) { page in
                        PageCard(page: page) { app.open(page) }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 30)
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await MainActor.run { app.addImagePage(img) }
                    }
                    await MainActor.run { photoItem = nil }
                }
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 22)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 14) {
                Pip(size: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Doodleland")
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // Darker subtitle: the old peach-on-peach (Theme.accent ≈ 2.2:1) was
                    // near-invisible; inkMuted reads clearly on the warm background.
                    Text("Color, paint & doodle")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.inkMuted)
                        .lineLimit(1)
                }
            }
            .layoutPriority(0)
            Spacer(minLength: 16)
            // The control cluster keeps its own size so it can never be squeezed into or
            // overlapped by the title at the narrowest supported landscape width.
            HStack(spacing: 10) {
                artButton
                stickerBookButton
                AudioToggles(muted: app.muted, musicOn: app.musicOn,
                             onMusic: { Sound.shared.play(.tap); app.toggleMusic() },
                             onSound: { Sound.shared.play(.tap); app.toggleMute() })
                ModeToggle(mode: $app.mode, requestBig: { app.requestGrownUp { app.mode = .big } })
            }
            .fixedSize()
            .layoutPriority(1)
        }
    }

    private var artButton: some View {
        // Read the on-disk count once per render; ArtStore.count does a synchronous
        // file read + JSON decode, so reuse it for both the label and the a11y string.
        let artCount = ArtStore.shared.count
        return Button {
            Sound.shared.play(.tap); app.showArt = true
        } label: {
            HStack(spacing: 7) {
                Text("🖼️").font(.system(size: 22))
                Text("\(artCount)")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.accentStrong)
            }
            .padding(.leading, 12).padding(.trailing, 16).frame(height: 48)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Color(hex: "efeae3"), lineWidth: 2))
            .shadow(color: .black.opacity(0.08), radius: 0, y: 4)
        }
        .buttonStyle(ToyPress())
        .id(app.artVersion)   // refresh the count after a completion
        .accessibilityLabel("My Art, \(artCount) pictures")
    }

    private var stickerBookButton: some View {
        Button {
            Sound.shared.play(.tap); app.showStickers = true
        } label: {
            HStack(spacing: 7) {
                Text("🏅").font(.system(size: 24))
                Text("\(app.stickers.count)")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.accentStrong)
            }
            .padding(.leading, 12).padding(.trailing, 16).frame(height: 48)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Color(hex: "efeae3"), lineWidth: 2))
            .shadow(color: .black.opacity(0.08), radius: 0, y: 4)
        }
        .buttonStyle(ToyPress())
        .accessibilityLabel("My sticker book, \(app.stickers.count) stickers")
    }

    // Wrapping chip bar so every category (incl. "Dinos"/"Mine") is always visible —
    // no hidden horizontal scroll where chips can sit permanently off-screen.
    private var themeBar: some View {
        FlowLayout(spacing: 10, lineSpacing: 10) {
            ForEach(THEME_LIST, id: \.id) { th in
                ThemeChip(emoji: th.emoji, label: th.label, selected: filter == th.id) {
                    Sound.shared.play(.tap); filter = th.id
                }
            }
            if !app.userPages.isEmpty {
                ThemeChip(emoji: "✏️", label: "Mine", selected: filter == "mine") {
                    Sound.shared.play(.tap); filter = "mine"
                }
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ThemeChip: View {
    let emoji: String
    let label: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(emoji).font(.system(size: 20))
                // Darker label on unselected chips for AA-legible contrast (was 8b8178 ≈ 3.7:1).
                Text(label).font(.system(size: 18, weight: .bold, design: .rounded))
            }
            .foregroundStyle(selected ? .white : Theme.ink)
            .padding(.vertical, 11).padding(.horizontal, 18)
            .background(Capsule().fill(selected ? Theme.accent : Color.white))
            .overlay(Capsule().stroke(selected ? Color.clear : Color(hex: "ece6df"), lineWidth: 2))
            .shadow(color: .black.opacity(0.06), radius: 0, y: 3)
        }
        .buttonStyle(ToyPress())
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CreateCard: View {
    let onCreate: () -> Void
    var body: some View {
        Button(action: onCreate) { CreateCardContent(symbol: "+", title: "Make your own") }
            .buttonStyle(ToyPress(scale: 0.97))
            .accessibilityLabel("Make your own page")
    }
}

struct AddCard: View {
    @EnvironmentObject var app: AppState
    @Binding var item: PhotosPickerItem?
    var body: some View {
        Button {
            app.requestGrownUp { app.photoPickerPending = true }   // grown-up gate before exposing Photos
        } label: {
            CreateCardContent(symbol: "⊕", title: "Add a picture", grownUp: true)
        }
        .buttonStyle(ToyPress(scale: 0.97))
        .photosPicker(isPresented: $app.photoPickerPending, selection: $item,
                      matching: .images, photoLibrary: .shared())
        .accessibilityLabel("Add a picture from your photos")
    }
}

struct CreateCardContent: View {
    let symbol: String
    let title: String
    /// When true, marks the card as a grown-up action with a small lock badge so it reads
    /// distinctly from the kid-facing "Make your own" card (which has no gate).
    var grownUp: Bool = false
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.radius - 12).fill(Theme.chip)
                RoundedRectangle(cornerRadius: Theme.radius - 12)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 3, dash: [9, 6]))
                Text(symbol).font(.system(size: 60, weight: .heavy, design: .rounded)).foregroundStyle(Theme.accent)
                if grownUp {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.accentStrong))
                        .overlay(Circle().stroke(Color.white, lineWidth: 3))
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(10)
                        .accessibilityHidden(true)
                }
            }
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            Text(title)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Color.white))
        .shadow(color: Color(hex: "3c2820").opacity(0.10), radius: 11, y: 8)
    }
}

struct PageCard: View {
    let page: ColoringPage
    let onOpen: () -> Void
    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 10) {
                PageArtView(page: page, tinted: true)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: Theme.radius - 12).fill(Theme.stageInset))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius - 12).stroke(Color(hex: "f0ece6"), lineWidth: 2))
                Text(page.name)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Color.white))
            .shadow(color: Color(hex: "3c2820").opacity(0.10), radius: 11, y: 8)
        }
        .buttonStyle(ToyPress(scale: 0.97))
        .accessibilityLabel(page.name)
        .accessibilityHint("Opens this picture to color")
    }
}
