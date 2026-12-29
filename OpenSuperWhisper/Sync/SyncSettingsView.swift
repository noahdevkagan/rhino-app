import AppKit
import SwiftUI

/// Settings → Sync. Mouse+Rhino Sync: one $5/month subscription, shared with
/// MeetMouse, that backs up dictation text end to end encrypted. Off by default.
struct SyncSettingsView: View {
    @State private var sync = SyncManager.shared
    @State private var emailText = SyncManager.shared.email
    @State private var code = ""
    @State private var recovery = ""
    @State private var savedKey = false
    @State private var confirmingStartOver = false
    @State private var confirmingOff = false
    @State private var confirmingSetUpAgain = false

    var body: some View {
        SPane(title: "Sync", subtitle: sync.isOn ? "On" : "Off") {
            switch sync.stage {
            case .off: offSection
            case .code: codeSection
            case .subscribe: subscribeSection
            case .enterRecoveryKey: recoverySection
            case .saveRecoveryKey(let key): saveKeySection(key)
            case .resetElsewhere: resetSection
            case .on: onSection
            }
            privacySection
        }
    }

    private var offSection: some View {
        SSection(title: "Mouse+Rhino Sync") {
            Text("Back up your dictation history and read it on your other Macs. Text only, never audio, encrypted on this Mac first: we store scrambled data we can't read. 30 days free with no card, then $5/month, and it covers MeetMouse too.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
            SRow(title: "Email") {
                field("you@example.com", text: $emailText, width: 220)
                    .onSubmit { sync.sendCode(to: emailText) }
            }
            HStack {
                Spacer()
                Button("Turn on Sync") { sync.sendCode(to: emailText) }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(sync.busy)
            }
            statusLine
        }
    }

    private var codeSection: some View {
        SSection(title: "Check your email") {
            SRow(title: "Email", hint: LocalizedStringKey(sync.email)) { EmptyView() }
            SRow(title: "Code") {
                field("6-digit code", text: $code, width: 120)
                    .onSubmit { sync.verify(code: code) }
            }
            HStack {
                Button("Use a different email") { sync.useDifferentEmail() }
                    .buttonStyle(.link)
                Spacer()
                Button("Continue") { sync.verify(code: code) }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(sync.busy)
            }
            statusLine
        }
    }

    private var subscribeSection: some View {
        SSection(title: sync.trialAvailable ? "Start your free 30 days" : "Restart Sync") {
            SRow(title: "Signed in as", hint: LocalizedStringKey(sync.email)) { EmptyView() }
            Text(sync.trialAvailable
                 ? "Free for 30 days, no card needed, for Rhino and MeetMouse together. After that Sync is $5/month if you add a card; if you don't, it just stops."
                 : "Your free trial has been used. Sync is $5/month for Rhino and MeetMouse together, starting today. Cancel any time in the billing page.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
            HStack {
                Button("Use a different email") { sync.useDifferentEmail() }
                    .buttonStyle(.link)
                Spacer()
                Button("I've finished, check again") { sync.checkSubscription() }
                    .disabled(sync.busy)
                Button(sync.trialAvailable ? "Start 30 days free…" : "Subscribe…") { sync.openCheckout() }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(sync.busy)
            }
            statusLine
        }
    }

    private var recoverySection: some View {
        SSection(title: "Enter your recovery key") {
            Text("Sync is already set up on this account (in MeetMouse or Rhino on another Mac). Type the recovery key you saved then; it unlocks your history on this Mac.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
            field("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX", text: $recovery, width: nil, monospaced: true)
                .onSubmit { sync.enterRecoveryKey(recovery) }
            HStack {
                Button("Lost it? Start over…") { confirmingStartOver = true }
                    .buttonStyle(.link)
                Spacer()
                Button("Unlock") { sync.enterRecoveryKey(recovery) }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(sync.busy)
            }
            .confirmationDialog("Start over?", isPresented: $confirmingStartOver, titleVisibility: .visible) {
                Button("Delete everything in Sync and start over", role: .destructive) { sync.startOver() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Without the recovery key nobody, including us, can read what's synced. Starting over deletes it from Sync (MeetMouse meetings too) and uploads this Mac's dictations fresh. Nothing saved on your Macs is touched.")
            }
            statusLine
        }
    }

    private var resetSection: some View {
        SSection(title: "Sync was reset on another device") {
            Text("Someone chose Start over in MeetMouse or Rhino on another device, so this Mac stopped syncing. Once it's set up there, enter the new recovery key here. Or set up again from this Mac, which replaces that setup and gives you a new recovery key.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Set up again from this Mac…") { confirmingSetUpAgain = true }
                    .buttonStyle(.link)
                Spacer()
                Button("Enter the new recovery key") { sync.checkAfterReset() }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(sync.busy)
            }
            .confirmationDialog("Set up Sync again from this Mac?", isPresented: $confirmingSetUpAgain,
                                titleVisibility: .visible) {
                Button("Set up again") { sync.setUpAgainAfterReset() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("If the other device is still setting up, wait for it and enter its recovery key instead. Two setups at once leave one device with a key that opens nothing.")
            }
            statusLine
        }
    }

    private func saveKeySection(_ key: String) -> some View {
        SSection(title: "Save your recovery key") {
            Text("You need this to read your history on another Mac, in MeetMouse or on the web. We can't show it again or reset it, because we never have it.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
            Text(key)
                .scaledFont(size: 14, design: .monospaced)
                .foregroundColor(STheme.textBright)
                .textSelection(.enabled)
            SRow(title: "I saved it somewhere safe, like a password manager") {
                SToggle(isOn: $savedKey)
            }
            HStack {
                Button("Copy recovery key") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(key, forType: .string)
                }
                Spacer()
                Button("Done") { sync.recoveryKeySaved() }
                    .buttonStyle(.borderedProminent).tint(STheme.accent)
                    .disabled(!savedKey)
            }
        }
    }

    private var onSection: some View {
        SSection(title: "Mouse+Rhino Sync") {
            SRow(title: "Account", hint: LocalizedStringKey(sync.email)) { EmptyView() }
            SRow(title: "Status", hint: LocalizedStringKey(statusText)) {
                Button("Sync now") { Task { await sync.syncNow() } }
                    .controlSize(.small)
            }
            HStack {
                Button("Manage subscription…") { sync.openCheckout() }
                    .controlSize(.small)
                Spacer()
                Button("Turn off…") { confirmingOff = true }
                    .controlSize(.small)
            }
            .confirmationDialog("Turn off Sync?", isPresented: $confirmingOff, titleVisibility: .visible) {
                Button("Turn off Sync") { sync.turnOff() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This Mac stops uploading and downloading. Dictations already synced stay in your account.")
            }
            statusLine
        }
    }

    private var privacySection: some View {
        SSection(title: "What syncs") {
            Text("Each finished dictation's text, with its date, app name, length, word count and model. Never audio, window titles or web addresses. It's encrypted on this Mac before it's sent. Older dictations upload in the background. Deleting a dictation here deletes it from Sync; the Retention setting doesn't. With Sync off, nothing leaves this Mac.")
                .scaledFont(size: 11.5).foregroundColor(STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statusText: String {
        if sync.paused { return "Paused: subscription ended (your synced history stays readable for 30 days)" }
        if sync.pendingCount > 0 { return "Uploading \(sync.pendingCount) dictation\(sync.pendingCount == 1 ? "" : "s")…" }
        let count = "\(sync.syncedCount) dictation\(sync.syncedCount == 1 ? "" : "s") synced"
        if let last = sync.lastSynced { return "\(count), \(last.formatted(.relative(presentation: .named)))" }
        return count
    }

    @ViewBuilder private var statusLine: some View {
        if let message = sync.message {
            Text(message)
                .scaledFont(size: 11.5)
                .foregroundColor(sync.messageIsError ? STheme.warn : STheme.hint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func field(_ prompt: String, text: Binding<String>, width: CGFloat?, monospaced: Bool = false) -> some View {
        TextField("", text: text, prompt: Text(prompt))
            .textFieldStyle(.plain)
            .scaledFont(size: 12, design: monospaced ? .monospaced : .default)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .frame(width: width)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: 7).fill(STheme.inputBg))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(STheme.controlBorder, lineWidth: 1))
    }
}
