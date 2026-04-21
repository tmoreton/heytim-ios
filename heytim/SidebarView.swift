import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var vm: ChatViewModel
    let onSelect: () -> Void

    @State private var expandedSections: Set<String> = []
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    categorySections
                    Divider()
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    recentsSection
                    Color.clear.frame(height: 80)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await vm.refreshHealth()
                await vm.refreshSessions()
            }

            newChatFAB
                .padding(.trailing, 16)
                .padding(.bottom, 20)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(vm)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            TimLogo(
                height: 36,
                fill: Theme.tealDark,
                stroke: Theme.tealDark
            )
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 24)
    }

    // MARK: - Recents (top 5 total)

    @ViewBuilder
    private var recentsSection: some View {
        SectionHeader(title: "Recents")

        if vm.isLoadingSessions && vm.sessions.isEmpty {
            ProgressView()
                .tint(Theme.tealDark)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        } else if vm.sessions.isEmpty {
            Text(vm.serverOnline ? "No past sessions yet." : "Run `tim start` to connect.")
                .font(.callout)
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        } else {
            sessionRows(vm.recentSessions)
        }
    }

    // MARK: - Collapsible category sections

    private var categorySections: some View {
        VStack(alignment: .leading, spacing: 0) {
            categoryGroup(
                key: "chat",
                icon: "bubble.left.and.bubble.right",
                title: "Chat",
                count: vm.chatCount
            ) {
                if vm.chatSessions.isEmpty {
                    emptyHint("No chat sessions yet.")
                } else {
                    sessionRows(vm.chatSessions)
                }
            }

            categoryGroup(
                key: "agents",
                icon: "person.crop.circle",
                title: "Agents",
                count: vm.agentsCount
            ) {
                if vm.agentSessionsByName.isEmpty {
                    emptyHint("No agent-specific sessions yet.")
                } else {
                    ForEach(vm.agentSessionsByName, id: \.agent) { group in
                        SubGroupHeader(title: group.agent, systemImage: "person.crop.circle")
                        sessionRows(group.sessions)
                    }
                }
            }

            categoryGroup(
                key: "code",
                icon: "chevron.left.slash.chevron.right",
                title: "Code",
                count: vm.codeCount
            ) {
                if vm.codeSessionsByFolder.isEmpty {
                    emptyHint("No code sessions yet.")
                } else {
                    ForEach(vm.codeSessionsByFolder, id: \.folder) { group in
                        SubGroupHeader(title: group.folder, systemImage: "folder")
                        sessionRows(group.sessions)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func categoryGroup<Content: View>(
        key: String,
        icon: String,
        title: String,
        count: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isOpen = expandedSections.contains(key)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isOpen { expandedSections.remove(key) }
                    else { expandedSections.insert(key) }
                }
            } label: {
                HStack(spacing: 16) {
                    Image(systemName: icon)
                        .font(.system(size: 18))
                        .frame(width: 24)
                    Text(title)
                        .font(.system(size: 18))
                    Text("\(count)")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                }
                .foregroundColor(Theme.textPrimary)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                content()
                    .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 36)
            .padding(.vertical, 6)
    }

    // MARK: - Session rows

    @ViewBuilder
    private func sessionRows(_ sessions: [SessionSummary]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sessions) { session in
                SessionRow(
                    title: rowTitle(for: session),
                    subtitle: session.subtitle,
                    isSelected: session.id == vm.currentSessionId
                ) {
                    Task {
                        await vm.openSession(session)
                        onSelect()
                    }
                }
                .contextMenu {
                    Button(role: .destructive) {
                        Task { await vm.deleteSession(session) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    private func rowTitle(for session: SessionSummary) -> String {
        if session.id == vm.currentSessionId {
            let derived = sessionTitle(from: vm.messages, fallback: session.id)
            if derived != session.id { return derived }
        }
        return session.displayTitle
    }

    // MARK: - New chat FAB

    private var newChatFAB: some View {
        Button {
            vm.newChat()
            onSelect()
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.tealGradient)
                    .frame(width: 48, height: 48)
                    .shadow(color: Theme.tealDark.opacity(0.3), radius: 8, y: 2)
                Image(systemName: "plus.bubble.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.white)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Subviews

private struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.footnote)
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
    }
}

private struct SubGroupHeader: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 12))
                .foregroundColor(Theme.textSecondary)
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.textSecondary)
        }
        .padding(.horizontal, 36)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

private struct SessionRow: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundColor(Theme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 36)
            .padding(.trailing, 16)
            .padding(.vertical, 8)
            .background(
                isSelected ? Theme.tealDark.opacity(0.08) : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
