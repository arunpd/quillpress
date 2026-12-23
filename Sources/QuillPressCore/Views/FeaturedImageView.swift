import SwiftUI
import UniformTypeIdentifiers

struct ImageUseReview: View {
    @Bindable var state: AppState
    let draftID: UUID
    var body: some View {
        if let draft = state.draft(for:draftID), draft.hasFeaturedImage {
            VStack(alignment:.leading,spacing:9) {
                TextField("Image credit, if required",text:Binding(
                    get: { state.draft(for:draftID)?.imageCredit ?? "" },
                    set: { value in state.mutateDraft(id:draftID) { $0.imageCredit = value.isEmpty ? nil : value } }))
                Text("The credit appears at the end of the post.").font(.caption).foregroundStyle(state.palette.inkMuted)
                if draft.requiresImageReview {
                    if let host = URL(string:draft.remoteFeaturedImageURL ?? "")?.host {
                        Text("Image from \(host)").font(.callout).textSelection(.enabled)
                    }
                    Toggle("I’ve checked that I can use this image and added any required credit.",isOn:Binding(
                        get:{ state.reviewedImage(draft) },
                        set:{ approved in
                            if let current = state.draft(for:draftID) { state.reviewImage(current,approved:approved) }
                        }))
                    Button("Leave image out") {
                        state.mutateDraft(id:draftID, saveImmediately:true) { $0.removeFeaturedImage() }
                    }.buttonStyle(.link)
                }
            }.fixedSize(horizontal:false,vertical:true)
        }
    }
}

/// Shared by Classic, Focus, the inspector and the WordPress block editor.
struct FeaturedImageView: View {
    @Bindable var state: AppState
    let draftID: UUID
    var compact = false
    @State private var library = false
    @State private var details = false
    @State private var expanded = false
    @State private var thumbnail: NSImage?
    private var p: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.draft(for:draftID) ?? ArticleDraft.empty() }

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if state.isFocusMode && !expanded {
                Button { expanded = true } label: {
                    Label(draft.hasFeaturedImage ? "Edit featured image" : "Add featured image",systemImage:"photo")
                }.buttonStyle(.plain).foregroundStyle(p.accent)
            } else {
                if draft.hasFeaturedImage {
                    artwork
                        .frame(height:compact ? 126 : 164)
                        .clipShape(RoundedRectangle(cornerRadius:9))
                        .overlay(alignment:.bottomLeading) {
                            Text(draft.featuredImageOrigin ?? "Featured image")
                                .font(.caption).lineLimit(1).padding(.horizontal,8).padding(.vertical,4)
                                .foregroundStyle(.white).background(.black.opacity(0.62),in:RoundedRectangle(cornerRadius:5)).padding(9)
                        }
                }
                EditorialFlowLayout(spacing:13,rowSpacing:10) {
                    Button { pick() } label: { Label(draft.hasFeaturedImage ? "Replace" : compact ? "Upload" : "Add featured image",systemImage:"photo") }
                    if state.activeSite != nil {
                        Button { library = true } label: { Label("Library",systemImage:"photo.on.rectangle") }
                    }
                    if state.paidTools || state.showProFeaturePreviews {
                        Button { Task { await state.generateAICoverForDraft(id:draftID) } } label: {
                            Label(state.paidTools ? "Generate" : "AI Cover · PRO",systemImage:"sparkles")
                        }
                    }
                    if state.paidTools && !draft.sourceURL.isEmpty {
                        Button { Task { await state.fetchSourceImageCoverForDraft(id:draftID) } } label: {
                            Label("Source",systemImage:"link")
                        }
                    }
                    if draft.hasFeaturedImage {
                        Button { details.toggle() } label: { Label("Image details",systemImage:"slider.horizontal.3") }
                        Button { state.mutateDraft(id:draftID,saveImmediately:true) { $0.removeFeaturedImage() } } label: {
                            Image(systemName:"trash")
                        }.accessibilityLabel("Remove featured image").help("Remove featured image")
                    }
                    if state.isFocusMode { Button("Done") { expanded = false } }
                }.buttonStyle(.plain).foregroundStyle(p.accent).font(.system(size:12.5,weight:.medium))
                if draft.hasFeaturedImage && (details || draft.requiresImageReview && !state.reviewedImage(draft)) {
                    if draft.featuredMediaId == nil {
                        TextField("Image alt text",text:state.draftBinding(for:draftID).featuredImageAlt)
                    } else { Text("Alt text is managed in WordPress.").font(.caption) }
                    ImageUseReview(state:state,draftID:draftID)
                }
            }
        }.font(.callout).frame(maxWidth:.infinity,alignment:.leading)
        .disabled(state.isBusy || state.isSyncing)
        .sheet(isPresented:$library) {
            MediaLibrarySheetView(state:state,mode:.coverImage) { item in
                state.applyBlogMediaItem(item,toDraftId:draftID)
            }
        }
        .task(id:draft.featuredImageLocalPath) {
            thumbnail = nil
            guard let path = draft.featuredImageLocalPath else { return }
            let bytes = await Task.detached(priority:.userInitiated) {
                guard let data = try? Data(contentsOf:URL(fileURLWithPath:path)) else { return Data() }
                return WordPressService.compressToJPEG(data:data,maxWidth:1600) ?? data
            }.value
            if !Task.isCancelled { thumbnail = NSImage(data:bytes) }
        }
    }

    private var artwork: some View {
        GeometryReader { box in
            ZStack {
                p.elevatedBg
                if draft.featuredImageLocalPath != nil {
                    if let thumbnail { image(Image(nsImage:thumbnail),box.size) }
                    else { Label("Local image",systemImage:"photo") }
                } else if let url = draft.remoteFeaturedImageURL.flatMap(URL.init(string:)), url.scheme == "https" {
                    AsyncImage(url:url) { phase in
                        if let photo = phase.image { image(photo,box.size) }
                        else if phase.error != nil { Text("Preview unavailable") }
                        else { ProgressView().controlSize(.small) }
                    }
                } else if let id = draft.featuredMediaId {
                    Label("WordPress media #\(id)",systemImage:"photo")
                } else { Text("Preview unavailable") }
            }.frame(width:box.size.width,height:box.size.height).clipped()
        }
    }

    private func image(_ value: Image, _ size: CGSize) -> some View {
        value.resizable().scaledToFill().frame(width:size.width,height:size.height).clipped()
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg,.png,.webP,.heic]
        panel.prompt = "Set Featured Image"
        if panel.runModal() == .OK, let url = panel.url {
            state.mutateDraft(id:draftID,saveImmediately:true) {
                $0.removeFeaturedImage()
                $0.featuredImageLocalPath = url.path
                $0.featuredImageOrigin = "This Mac"
            }
        }
    }
}
