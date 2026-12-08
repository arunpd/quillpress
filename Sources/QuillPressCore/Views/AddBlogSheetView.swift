import SwiftUI

/// Smart Auto-Discovering WordPress Connection Wizard (automatically resolves subdirectory installs like /stories!)
struct AddBlogSheetView: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    enum AuthTab: String, CaseIterable, Identifiable, Hashable {
        case browser = "Browser Sign-In (Universal)"
        case password = "Username & Password"
        var id: String { rawValue }
    }

    @State private var rawURL = ""
    @State private var blogName = ""
    @State private var discovered: WPDiscoveredSite? = nil
    @State private var isDiscovering = false
    @State private var authTab: AuthTab = .browser
    @State private var username = ""
    @State private var password = ""

    private var palette: EditorialPalette { state.palette }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect a WordPress Blog")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Each writer signs in with their own WordPress account — passwords stay in macOS Keychain.")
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

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Step 1: Enter Blog URL & Auto-Discover
                    VStack(alignment: .leading, spacing: 8) {
                        Text("BLOG ADDRESS")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)

                        HStack(spacing: 8) {
                            TextField("e.g. yourblog.com or staging.trak.in", text: $rawURL)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13.5))
                                .padding(10)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                                .onSubmit { runDiscovery() }
                                .onChange(of: rawURL) { _, _ in
                                    discovered = nil
                                }

                            Button {
                                runDiscovery()
                            } label: {
                                if isDiscovering {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text("Detect Blog")
                                }
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                            .disabled(rawURL.trimmingCharacters(in: .whitespaces).isEmpty || isDiscovering)
                        }
                    }

                    // Live Discovered Site Card
                    if let d = discovered {
                        HStack(spacing: 12) {
                            SiteFaviconView(iconURL: d.iconURL, fallbackName: d.siteName, accent: palette.accent, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(d.siteName)
                                        .font(.system(size: 14, weight: .bold, design: .serif))
                                        .foregroundStyle(palette.inkPrimary)
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.sage)
                                }
                                Text(d.resolvedBaseURL)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(palette.sage.opacity(0.45), lineWidth: 1))
                    }

                    // Optional Display Label
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DISPLAY NAME (OPTIONAL)")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)
                        TextField("Auto-filled from blog title", text: $blogName)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .padding(9)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                    }

                    // Auth Method Picker
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SIGN-IN METHOD")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)

                        EditorialSegmentedControl(
                            options: AuthTab.allCases,
                            selection: $authTab,
                            palette: palette
                        ) { $0.rawValue }

                        if authTab == .browser {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Works on any WordPress 5.6+ HTTPS site with zero plugins.", systemImage: "checkmark.shield.fill")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(palette.sage)
                                Text("Clicking Sign In opens your blog's official WordPress approval screen in your browser, then returns you straight to QuillPress automatically via quillpress://.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.sidebarBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                TextField("WordPress Username or Email", text: $username)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .padding(9)
                                    .background(palette.cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                                SecureField("WordPress Password or Application Password", text: $password)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .padding(9)
                                    .background(palette.cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                                Text(discovered?.supportsDirectLogin == true
                                     ? "Direct WordPress username + password login detected on this site."
                                     : "Tip: On standard WordPress blogs, enter a WordPress Application Password here — or switch to Browser Sign-In above.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(discovered?.supportsDirectLogin == true ? palette.sage : palette.inkMuted)
                            }
                        }
                    }

                    if let err = state.errorToast {
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accent)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.accentSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(22)
            }
            .background(palette.canvasBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))

                Button {
                    submitConnection()
                } label: {
                    HStack(spacing: 6) {
                        if state.isBusy || isDiscovering { ProgressView().controlSize(.small) }
                        Text(authTab == .browser ? "Sign In via Browser →" : "Sign In & Connect")
                    }
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                .disabled(rawURL.trimmingCharacters(in: .whitespaces).isEmpty || state.isBusy || isDiscovering || (authTab == .password && (username.isEmpty || password.isEmpty)))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(palette.sidebarBg)
        }
        .frame(width: 540, height: 530)
        .preferredColorScheme(state.studioTheme.colorScheme)
    }

    private func runDiscovery() {
        let input = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        isDiscovering = true
        Task {
            let result = await WordPressService.discoverSite(rawInputURL: input)
            discovered = result
            if blogName.trimmingCharacters(in: .whitespaces).isEmpty {
                blogName = result.siteName
            }
            if result.supportsDirectLogin {
                authTab = .password
            }
            isDiscovering = false
        }
    }

    private func submitConnection() {
        let input = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        Task {
            let resolved: WPDiscoveredSite
            if let existing = discovered {
                resolved = existing
            } else {
                isDiscovering = true
                resolved = await WordPressService.discoverSite(rawInputURL: input)
                discovered = resolved
                isDiscovering = false
            }

            let succeeded: Bool
            if authTab == .browser {
                succeeded = await state.addBlogViaBrowserAuth(blogName: blogName, discovered: resolved)
            } else {
                succeeded = await state.addBlogViaPassword(blogName: blogName, discovered: resolved, username: username, password: password)
            }
            if succeeded {
                dismiss()
            }
        }
    }
}
