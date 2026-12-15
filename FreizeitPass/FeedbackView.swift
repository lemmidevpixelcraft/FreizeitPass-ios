//
//  FeedbackView.swift
//  FreizeitPass
//
//  Kleine Feedback-Seite: Nachricht per E-Mail an den Entwickler senden.
//  Nutzt den In-App-Mail-Composer (MessageUI); Fallback auf mailto:.
//

import SwiftUI
import MessageUI

struct FeedbackView: View {
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    // Ziel-Adresse für Feedback
    private let feedbackEmail = "lemmidevpixelcraft@gmail.com"

    @State private var category: FeedbackCategory = .idea
    @State private var message: String = ""
    @State private var showMailComposer = false
    @State private var showMailError = false
    @State private var sentConfirmation = false
    @FocusState private var messageFocused: Bool

    private var trimmed: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSend: Bool { !trimmed.isEmpty }

    private var subject: String {
        "FreizeitPass Feedback – \(NSLocalizedString(category.rawKey, comment: ""))"
    }
    private var deviceInfo: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\n\n—\nApp \(v) (\(b)), iOS \(UIDevice.current.systemVersion)"
    }
    private var fullBody: String { trimmed + deviceInfo }

    var body: some View {
        Form {
            Section {
                Text("feedback_intro")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section("feedback_category") {
                Picker("feedback_category", selection: $category) {
                    ForEach(FeedbackCategory.allCases, id: \.self) { c in
                        Text(c.labelKey).tag(c)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("feedback_message") {
                TextEditor(text: $message)
                    .frame(minHeight: 140)
                    .focused($messageFocused)
                    .overlay(alignment: .topLeading) {
                        if message.isEmpty {
                            Text("feedback_placeholder")
                                .foregroundStyle(.secondary).padding(.top, 8).padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
            }

            Section {
                Button {
                    send()
                } label: {
                    Label("feedback_send", systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!canSend)
            } footer: {
                Text("feedback_privacy_note").font(.caption)
            }
        }
        .navigationTitle("feedback_title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer(); Button("done") { messageFocused = false }
            }
        }
        .sheet(isPresented: $showMailComposer) {
            MailComposeView(recipients: [feedbackEmail], subject: subject, body: fullBody) { result in
                showMailComposer = false
                if result == .sent { sentConfirmation = true }
            }
        }
        .alert("feedback_sent_title", isPresented: $sentConfirmation) {
            Button("ok") { dismiss() }
        } message: { Text("feedback_sent_body") }
        .alert("feedback_no_mail_title", isPresented: $showMailError) {
            Button("feedback_copy_email") { UIPasteboard.general.string = feedbackEmail }
            Button("cancel", role: .cancel) {}
        } message: { Text("feedback_no_mail_body \(feedbackEmail)") }
    }

    private func send() {
        messageFocused = false
        if MFMailComposeViewController.canSendMail() {
            showMailComposer = true
        } else {
            // Fallback: mailto: öffnen
            let s = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let b = fullBody.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            if let url = URL(string: "mailto:\(feedbackEmail)?subject=\(s)&body=\(b)"),
               UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            } else {
                showMailError = true
            }
        }
    }
}

enum FeedbackCategory: String, CaseIterable {
    case idea, bug, other
    // Schlüssel als String (für NSLocalizedString, z.B. im E-Mail-Betreff)
    var rawKey: String {
        switch self {
        case .idea: return "feedback_cat_idea"
        case .bug: return "feedback_cat_bug"
        case .other: return "feedback_cat_other"
        }
    }
    // Schlüssel als LocalizedStringKey (für SwiftUI-Views wie Text/Label)
    var labelKey: LocalizedStringKey { LocalizedStringKey(rawKey) }
    var symbol: String {
        switch self {
        case .idea: return "lightbulb"
        case .bug: return "ladybug"
        case .other: return "text.bubble"
        }
    }
}

// UIKit-Mail-Composer als SwiftUI-Wrapper
struct MailComposeView: UIViewControllerRepresentable {
    let recipients: [String]
    let subject: String
    let body: String
    let onFinish: (MFMailComposeResult) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.mailComposeDelegate = context.coordinator
        vc.setToRecipients(recipients)
        vc.setSubject(subject)
        vc.setMessageBody(body, isHTML: false)
        return vc
    }
    func updateUIViewController(_ vc: MFMailComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: (MFMailComposeResult) -> Void
        init(onFinish: @escaping (MFMailComposeResult) -> Void) { self.onFinish = onFinish }
        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            controller.dismiss(animated: true) { self.onFinish(result) }
        }
    }
}
