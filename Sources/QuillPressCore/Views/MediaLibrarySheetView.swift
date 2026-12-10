import SwiftUI

/// Searchable WordPress Media Library Picker (reuse existing blog photos as Cover Image or Inline Image)
struct MediaLibrarySheetView: View {
    enum Mode {
        case coverImage
        case inlineImage
    }

    @Bindable var state: AppState
    let mode: Mode
    let onSelect: (WPMediaItem) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var items: [WPMediaItem] = []
    @State private var isLoading = false

    private var palette: EditorialPalette { state.palette }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode == .coverImage ? "Choose Cover from Blog Media" : "Insert Image from Blog Media")
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text(state.activeSite.map { "Searching media library on \($0.name)" } ?? "Connect a WordPress blog first")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(palette.elevatedBg)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 15)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Search Bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.inkMuted)
                TextField("Search blog photos by keyword (e.g. AI, iPhone, startup)…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.inkPrimary)
                    .onSubmit { Task { await runSearch() } }
                if !query.isEmpty {
                    Button {
                        query = ""
                        Task { await runSearch() }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(palette.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
                Button("Search") {
                    Task { await runSearch() }
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                .disabled(isLoading)
            }
            .padding(14)
            .background(palette.canvasBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Results Grid
            if isLoading {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView()
                    Text("Loading media from \(state.activeSite?.name ?? "WordPress")…")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasBg)
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28))
                        .foregroundStyle(palette.inkMuted)
                    Text("No Matching Blog Images")
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Try a broader keyword or clear the search box to browse recent uploads.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasBg)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 12)], spacing: 12) {
                        ForEach(items) { item in
                            Button {
                                onSelect(item)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    AsyncImage(url: URL(string: item.thumbnailURL)) { phase in
                                        switch phase {
                                        case .success(let image):
                                            image.resizable().scaledToFill()
                                        default:
                                            Rectangle().fill(palette.elevatedBg)
                                                .overlay(Image(systemName: "photo").foregroundStyle(palette.inkMuted))
                                        }
                                    }
                                    .frame(height: 102)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    Text(item.title.isEmpty ? "Image #\(item.id)" : item.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)

                                    if let w = item.width, let h = item.height {
                                        Text("\(w)×\(h) · #\(item.id)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(palette.inkMuted)
                                    }
                                }
                                .padding(8)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
                .background(palette.canvasBg)
            }
        }
        .frame(width: 660, height: 500)
        .preferredColorScheme(state.studioTheme.colorScheme)
        .onAppear {
            Task { await runSearch() }
        }
    }

    private func runSearch() async {
        isLoading = true
        defer { isLoading = false }
        items = await state.searchActiveBlogMedia(query: query)
    }
}
