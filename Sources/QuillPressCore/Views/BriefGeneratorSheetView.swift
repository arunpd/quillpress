import SwiftUI

/// Clean AI Story Brief Generator Sheet
struct BriefGeneratorSheetView: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var angle = ""
    @State private var sourceURL = ""
    @State private var notes = ""
    @State private var urgentPublish = false

    private var palette: EditorialPalette { state.palette }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Draft Story with AI")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Using \(state.selectedProvider.rawValue) · \(state.selectedModel) — natural human voice, zero em-dashes.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(palette.elevatedBg)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(22)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            VStack(alignment: .leading, spacing: 16) {
                if StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("SOURCE ARTICLE URL (OPTIONAL)")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)
                        TextField("https://example.com/news-story", text: $sourceURL)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                            .padding(10)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("TOPIC OR EDITORIAL ANGLE")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(palette.inkMuted)
                    TextField("e.g. Deep-dive on why open-source desktop tools are winning back writers", text: $angle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .padding(10)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("PRESS RELEASE, INTERVIEW NOTES OR SOURCE TEXT (OPTIONAL)")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(palette.inkMuted)
                    TextEditor(text: $notes)
                        .font(.system(size: 13))
                        .frame(height: 120)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                }

                if StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("FEATURED COVER IMAGE STRATEGY")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)
                        Picker("Featured Image", selection: Binding(
                            get: { state.featuredImageStrategy },
                            set: { newVal in
                                state.featuredImageStrategy = newVal
                                state.saveState()
                            }
                        )) {
                            ForEach(FeaturedImageStrategy.allCases) { strat in
                                Text(strat.rawValue).tag(strat)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                } else if state.showProFeaturePreviews {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            state.activeProUpgradeTopic = .smartCovers
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "photo.stack")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.accent)
                            Text("Smart 3-Tier Auto Covers (Source → Blog Library → AI Cover)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Text("PRO")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(palette.accentSoft)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                if StudioExtensionRegistry.shared.has(.urgentAutoPublish) {
                    Toggle(isOn: $urgentPublish) {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .foregroundStyle(palette.accent)
                            Text("Urgent story: publish directly to \(state.activeSite?.name ?? "WordPress") immediately")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                    }
                    .disabled(state.activeSite == nil)
                }
            }
            .padding(22)
            .background(palette.canvasBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                Button {
                    let u = sourceURL; let a = angle; let n = notes; let pub = urgentPublish
                    dismiss()
                    Task { await state.draftFromURLIntoCurrentStory(sourceURL: u, angle: a, pastedNotes: n, publishNow: pub, createNewDraft: true) }
                } label: {
                    Label(urgentPublish ? "Draft & Publish Now" : "Draft Story", systemImage: urgentPublish ? "bolt.fill" : "sparkles")
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                .disabled(state.isBusy || (sourceURL.trimmingCharacters(in: .whitespaces).isEmpty && angle.trimmingCharacters(in: .whitespaces).isEmpty && notes.trimmingCharacters(in: .whitespaces).isEmpty))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(palette.sidebarBg)
        }
        .frame(width: 560, height: 530)
        .preferredColorScheme(state.studioTheme.colorScheme)
    }
}
