import SwiftUI

/// Server settings sheet. Lets the user point the app at a tim backend on a
/// different host — e.g. a Mac running `tim start --tailscale` reachable via
/// its Tailscale MagicDNS hostname (`mymac.tail-xxxx.ts.net`) or 100.x.y.z IP.
struct SettingsView: View {
    @EnvironmentObject var vm: ChatViewModel
    @ObservedObject var settings = ServerSettings.shared
    @Environment(\.dismiss) private var dismiss

    @State private var testResult: TestResult?
    @State private var testing = false
    @State private var showScanner = false
    @State private var scanError: String?

    enum TestResult: Equatable {
        case ok
        case fail(String)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerBlurb
                    primaryAction
                    serverCard
                    testRow
                    currentURLCard
                    resetButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Task {
                            await vm.bootstrap()
                            dismiss()
                        }
                    }
                    .foregroundColor(Theme.tealDark)
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { payload in handleScan(payload) }
            }
        }
    }

    // MARK: - Sections

    private var headerBlurb: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tim server")
                .font(.system(size: 28, weight: .regular, design: .serif))
                .foregroundColor(Theme.textPrimary)
            Text("Connect the app to your `tim start` backend. On the same Mac the defaults work. For remote access, run `tim start --tailscale` on your Mac and enter the URL from its banner — or just scan its QR code.")
                .font(.system(size: 14))
                .foregroundColor(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    private var primaryAction: some View {
        Button {
            showScanner = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 18, weight: .semibold))
                Text("Scan QR from `tim start`")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.tealGradient)
                    .shadow(color: Theme.tealDark.opacity(0.25), radius: 10, y: 4)
            )
        }
        .buttonStyle(.plain)
    }

    private var serverCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            LabeledField(label: "Host", placeholder: "localhost", text: $settings.host, keyboard: .URL)
            Divider().padding(.leading, 96)
            LabeledField(label: "Port", placeholder: "8080", number: $settings.port)
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
        )
    }

    @ViewBuilder
    private var testRow: some View {
        HStack(spacing: 12) {
            Button {
                Task { await runTest() }
            } label: {
                HStack(spacing: 8) {
                    if testing {
                        ProgressView().tint(Theme.tealDark)
                    } else {
                        Image(systemName: "wifi")
                    }
                    Text(testing ? "Testing…" : "Test connection")
                        .fontWeight(.medium)
                }
                .foregroundColor(Theme.tealDark)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule().fill(Theme.tealDark.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
            .disabled(testing || settings.host.trimmingCharacters(in: .whitespaces).isEmpty)

            if let testResult { resultBadge(for: testResult) }
            Spacer()
        }

        if let scanError {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text(scanError)
                    .font(.footnote)
                    .foregroundColor(Theme.textSecondary)
            }
        }
    }

    private func resultBadge(for result: TestResult) -> some View {
        HStack(spacing: 6) {
            switch result {
            case .ok:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text("Connected")
                    .foregroundColor(Theme.textPrimary)
            case .fail(let msg):
                Image(systemName: "xmark.octagon.fill")
                    .foregroundColor(.red)
                Text(msg)
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
        .font(.footnote)
    }

    private var currentURLCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Current URL")
                .font(.footnote)
                .foregroundColor(Theme.textSecondary)
            Text(settings.baseURL.absoluteString)
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
        )
    }

    private var resetButton: some View {
        Button {
            settings.resetToLocalhost()
            testResult = nil
            scanError = nil
        } label: {
            Text("Reset to localhost")
                .font(.system(size: 15))
                .foregroundColor(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func runTest() async {
        testing = true
        testResult = nil
        defer { testing = false }
        do {
            let ok = try await vm.api.health()
            testResult = ok ? .ok : .fail("Server responded but not ok")
        } catch {
            testResult = .fail(error.localizedDescription)
        }
    }

    private func handleScan(_ payload: String) {
        scanError = nil
        testResult = nil
        if settings.apply(urlString: payload) {
            Task { await runTest() }
        } else {
            scanError = "Couldn't parse that QR code as a server URL."
        }
    }
}

// MARK: - Row component

private struct LabeledField: View {
    let label: String
    let placeholder: String
    var text: Binding<String>? = nil
    var number: Binding<Int>? = nil
    var keyboard: UIKeyboardType = .default

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 64, alignment: .leading)
            if let text {
                TextField(placeholder, text: text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(keyboard)
                    .font(.system(size: 16))
                    .foregroundColor(Theme.textPrimary)
            } else if let number {
                TextField(placeholder, value: number, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .font(.system(size: 16))
                    .foregroundColor(Theme.textPrimary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
