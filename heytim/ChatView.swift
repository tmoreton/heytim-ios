import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ChatView: View {
    @EnvironmentObject var vm: ChatViewModel
    let onMenu: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Group {
                if vm.isEmptyChat {
                    emptyState
                } else {
                    transcript
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .dismissKeyboardOnTap()
            InputBar()
        }
        .background(
            Theme.background.ignoresSafeArea()
        )
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            CircleIconButton(system: "line.3.horizontal", action: onMenu)
            Spacer()
            modelPickerMenu
            Spacer()
            CircleIconButton(
                system: "square.and.pencil",
                tint: .white,
                background: nil,
                gradient: Theme.tealGradient
            ) {
                vm.newChat()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var modelPickerMenu: some View {
        Menu {
            Section("Model") {
                if vm.models.isEmpty {
                    Text("No models available")
                } else {
                    ForEach(vm.models) { model in
                        Button {
                            vm.selectedModel = model.id
                        } label: {
                            if model.id == vm.selectedModel {
                                Label(model.label, systemImage: "checkmark")
                            } else {
                                Text(model.label)
                            }
                        }
                    }
                }
            }
            Section("Agent") {
                ForEach(vm.agents) { agent in
                    Button {
                        vm.setAgent(agent.name)
                    } label: {
                        if agent.name == vm.selectedAgent {
                            Label(agent.name, systemImage: "checkmark")
                        } else {
                            Text(agent.name)
                        }
                    }
                }
            }
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Text(vm.currentModelLabel)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.textSecondary)
                }
                Text(vm.selectedAgent)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            .contentShape(Rectangle())
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let tod: String
        switch hour {
        case 5..<12: tod = "morning"
        case 12..<17: tod = "afternoon"
        case 17..<22: tod = "evening"
        default: tod = "night"
        }
        return "How can I help you this \(tod)?"
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            Spacer()
            TimLogo(height: 48, fill: Theme.tealDark, stroke: Theme.tealDark)
                .padding(.horizontal, 40)
            Text(greeting)
                .font(Theme.serifLarge)
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer()
            if !vm.serverOnline {
                offlineNotice
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            } else if let err = vm.errorMessage {
                Text(err)
                    .font(.footnote)
                    .foregroundColor(.red)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var offlineNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text("Can't reach tim server at \(vm.api.baseURL.absoluteString). Run `tim start`.")
                .font(.footnote)
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(vm.visibleMessages.enumerated()), id: \.offset) { idx, msg in
                        MessageBubble(message: msg)
                            .id(idx)
                    }
                    if vm.isSending {
                        HStack {
                            TimLogo(
                                height: 20,
                                fill: Theme.tealDark,
                                stroke: Theme.tealDark,
                                animated: true
                            )
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .id("typing")
                    }
                    if let err = vm.errorMessage {
                        Text(err).font(.footnote).foregroundColor(.red)
                            .padding(.horizontal, 20)
                    }
                }
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: vm.visibleMessages.count) { _, newValue in
                withAnimation {
                    proxy.scrollTo(max(0, newValue - 1), anchor: .bottom)
                }
            }
            .onChange(of: vm.isSending) { _, sending in
                if sending {
                    withAnimation { proxy.scrollTo("typing", anchor: .bottom) }
                }
            }
            // Fires on first appear and whenever the session changes. The tiny
            // sleep gives LazyVStack a chance to lay rows out before we scroll.
            .task(id: vm.currentSessionId) {
                try? await Task.sleep(nanoseconds: 50_000_000)
                let last = vm.visibleMessages.count - 1
                guard last >= 0 else { return }
                proxy.scrollTo(last, anchor: .bottom)
            }
        }
    }
}

// MARK: - Top Bar Circle Button

private struct CircleIconButton: View {
    let system: String
    var tint: Color = Theme.textPrimary
    var background: Color? = Theme.surface
    var gradient: LinearGradient? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if let gradient {
                    Circle().fill(gradient)
                } else if let background {
                    Circle().fill(background)
                }
                Image(systemName: system)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(tint)
            }
            .frame(width: 38, height: 38)
            .shadow(color: .black.opacity(0.05), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage

    private static let bodyFont: Font = .system(size: 17, design: .serif)

    var body: some View {
        if message.role == "user" {
            HStack(alignment: .top) {
                Spacer(minLength: 48)
                Text(message.content ?? "")
                    .font(Self.bodyFont)
                    .foregroundColor(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Theme.bubbleUser)
                    )
                    .padding(.horizontal, 16)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                MarkdownText(text: message.content ?? "", baseFont: Self.bodyFont)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Input Bar

struct InputBar: View {
    @EnvironmentObject var vm: ChatViewModel
    @StateObject private var speech = SpeechRecognizer()
    @FocusState private var focused: Bool
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var showPhotosPicker = false
    @State private var draftBeforeDictation: String = ""

    var body: some View {
        VStack(spacing: 0) {
            if !vm.pendingAttachments.isEmpty {
                attachmentStrip
            }
            if let err = speech.authorizationError {
                Text(err)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }

            HStack(alignment: .bottom, spacing: 6) {
                plusButton
                TextField(placeholderText, text: $vm.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .lineLimit(1...6)
                    .focused($focused)
                    .padding(.vertical, 9)
                    .onSubmit { Task { await vm.send() } }
                micButton
                if canSend { sendButton }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.inputBackground)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .onChange(of: photoItems) { _, items in
            Task { await loadPhotos(items) }
        }
        .photosPicker(
            isPresented: $showPhotosPicker,
            selection: $photoItems,
            maxSelectionCount: 5,
            matching: .images
        )
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf, .image, .text, .plainText],
            allowsMultipleSelection: true
        ) { result in
            handleFileImport(result)
        }
    }

    // MARK: - Plus menu

    private var plusButton: some View {
        Menu {
            Button {
                showPhotosPicker = true
            } label: {
                Label("Photos", systemImage: "photo")
            }
            Button {
                showFileImporter = true
            } label: {
                Label("Files (PDF, etc.)", systemImage: "doc")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .regular))
                .foregroundColor(Theme.textPrimary)
                .frame(width: 38, height: 38)
                .contentShape(Rectangle())
        }
    }

    // MARK: - Mic (speech-to-text)

    private var micButton: some View {
        Button {
            Task {
                if !speech.isRecording {
                    draftBeforeDictation = vm.draft
                    speech.onTranscript = { text in
                        let sep = draftBeforeDictation.isEmpty ? "" : " "
                        vm.draft = draftBeforeDictation + sep + text
                    }
                }
                await speech.toggle()
            }
        } label: {
            ZStack {
                if speech.isRecording {
                    Circle().fill(Theme.tealDark)
                } else {
                    Circle().fill(Color.clear)
                }
                Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                    .font(.system(size: 18))
                    .foregroundColor(speech.isRecording ? .white : Theme.textPrimary)
            }
            .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Send

    private var sendButton: some View {
        Button {
            if speech.isRecording { speech.stop() }
            Task { await vm.send() }
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.tealGradient)
                    .frame(width: 38, height: 38)
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .buttonStyle(.plain)
        .disabled(vm.isSending)
    }

    private var canSend: Bool {
        !vm.isSending &&
        (!vm.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !vm.pendingAttachments.isEmpty)
    }

    private var placeholderText: String {
        if speech.isRecording { return "Listening…" }
        return vm.isEmptyChat ? "Chat with Tim" : "Reply to Tim"
    }

    // MARK: - Attachments strip

    private var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.pendingAttachments) { att in
                    AttachmentChip(attachment: att) {
                        vm.removeAttachment(att.id)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
        }
    }

    // MARK: - Picker handlers

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let name = "photo-\(UUID().uuidString.prefix(8)).jpg"
                let mime = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
                vm.addAttachment(PendingAttachment(name: name, mime: mime, data: data))
            }
        }
        photoItems = []
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            let gotAccess = url.startAccessingSecurityScopedResource()
            defer { if gotAccess { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { continue }
            let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            vm.addAttachment(PendingAttachment(name: url.lastPathComponent, mime: mime, data: data))
        }
    }
}

private struct AttachmentChip: View {
    let attachment: PendingAttachment
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if attachment.isImage, let uiImage = UIImage(data: attachment.data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Image(systemName: attachment.isPDF ? "doc.richtext" : "doc")
                    .foregroundColor(Theme.tealDark)
                    .frame(width: 28, height: 28)
            }
            Text(attachment.name)
                .font(.caption)
                .lineLimit(1)
                .foregroundColor(Theme.textPrimary)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(Theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 10).fill(Theme.surface)
        )
    }
}
