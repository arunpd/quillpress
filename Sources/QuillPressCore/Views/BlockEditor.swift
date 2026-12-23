import SwiftUI

/// Restrict in-place edits to unformatted text nodes of simple top-level blocks.
/// All surrounding bytes, including JSON attributes, stay in the saved source.
enum BlockText {
    struct Field: Identifiable {
        let id: Int
        let label: String
        let range: NSRange
        let text: String
    }
    static func fields(_ source: String) -> [Field] {
        guard let regex = try? NSRegularExpression(pattern: #"(?s)<!--\s*wp:(paragraph|heading)(?:\s+\{(?:(?!-->).)*?\})?\s*-->\s*<(p|h[1-6])(?:\s[^<>]*)?>([^<>]*)</\2>\s*<!--\s*/wp:\1\s*-->"#) else { return [] }
        let matches = regex.matches(in: source,range:NSRange(source.startIndex...,in:source))
        var last = 0
        let string = source as NSString
        var fields: [Field] = []
        for match in matches {
            let gap = string.substring(with:NSRange(location:last,length:match.range.location-last))
            guard gap.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return [] }
            let raw = string.substring(with:match.range(at:3))
            fields.append(Field(id: fields.count,label:string.substring(with:match.range(at:1)),range:match.range(at:3),text:EditorialHTMLConverter.decodeEntities(raw)))
            last = NSMaxRange(match.range)
        }
        return string.substring(from:last).trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? fields : []
    }
    static func updating(_ source: String, index: Int, value: String) -> String {
        let list = fields(source)
        guard list.indices.contains(index) else { return source }
        return (source as NSString).replacingCharacters(in:list[index].range,with:EditorialHTMLConverter.escapeHTML(value))
    }
    static func structure(_ source:String) -> String? {
        let list = fields(source)
        guard !list.isEmpty else { return nil }
        let copy = NSMutableString(string:source)
        for item in list.reversed() { copy.replaceCharacters(in:item.range, with:"") }
        return copy as String
    }
    static func safeEdit(from baseline:String?, to proposed:String) -> Bool {
        guard let baseline, let skeleton = structure(baseline) else { return false }
        return skeleton == structure(proposed)
    }
}

struct BlockEditor: View {
    @Bindable var state: AppState
    let story: ArticleDraft
    var body: some View {
        let fields = BlockText.fields(story.htmlBody)
        VStack(alignment:.leading, spacing:16) {
            HStack {
                Label(fields.isEmpty ? "Protected WordPress blocks" : "WordPress text editor", systemImage:"doc.text")
                Spacer()
                Button("Create editable HTML copy") { state.htmlCopy(story) }
                if !fields.isEmpty { Button("Pre-flight") { state.showPublishSheet = true } }
            }
            if !state.inspectorOpen || state.isFocusMode {
                FeaturedImageView(state:state,draftID:story.id,compact:true).id(story.id)
            }
            if fields.isEmpty {
                Text("Complex blocks are read-only. An HTML copy may omit synced patterns and interactive content.")
                ScrollView { Text(story.originalBody ?? story.htmlBody).font(.body.monospaced()).textSelection(.enabled) }
            } else {
                TextField("Title",text:state.draftBinding(for:story.id).title,axis:.vertical).font(.title.bold())
                Text("Edit text while preserving block settings. For layout changes, use WordPress.").foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        ForEach(fields) { field in
                            TextField(field.label, text: Binding(get:{field.text},set:{ text in
                                state.mutateDraft(id:story.id) {
                                    $0.htmlBody = BlockText.updating($0.htmlBody,index:field.id,value:text)
                                    $0.updatedAt = Date()
                                }
                            }),axis:.vertical).font(field.label == "heading" ? .title2.bold() : .body)
                        }
                    }.textFieldStyle(.plain)
                }
            }
        }.padding(36).frame(maxWidth:.infinity)
    }
}
