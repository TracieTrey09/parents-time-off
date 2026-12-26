import SwiftUI
import CoreData

// MARK: - Messages Button

/// Button on a request card that opens its conversation. Shows how many
/// messages there are so far.
struct RequestMessagesButton: View {
    @ObservedObject var request: CareRequest
    let senderName: String
    let senderRole: UserRole

    @State private var showMessages = false

    /// Messages from other people that haven't been opened yet.
    private var unread: Int {
        MessageReadTracker.shared.unreadCount(in: request, as: senderName, role: senderRole)
    }

    var body: some View {
        Button {
            showMessages = true
        } label: {
            HStack(spacing: 8) {
                Label(
                    request.messages.isEmpty
                        ? "Ask a question"
                        : "Messages (\(request.messages.count))",
                    systemImage: "bubble.left.and.bubble.right"
                )

                // Stands out when there's something new to read.
                if unread > 0 {
                    Text("\(unread) new")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.red, in: .capsule)
                }
            }
        }
        // Borderless so it's tappable on its own inside a list row.
        .buttonStyle(.borderless)
        .font(.footnote)
        .accessibilityValue(unread > 0 ? "\(unread) unread" : "")
        .sheet(isPresented: $showMessages) {
            RequestMessagesView(
                request: request,
                senderName: senderName,
                senderRole: senderRole
            )
        }
    }
}

// MARK: - Conversation

/// The conversation about one request. Everyone the request was sent to, and the
/// parent, can read it and add messages.
struct RequestMessagesView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @ObservedObject var request: CareRequest
    /// Who is writing, shown on the messages they send.
    let senderName: String
    let senderRole: UserRole

    @State private var draft = ""

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    if request.messages.isEmpty {
                        ContentUnavailableView(
                            "No messages yet",
                            systemImage: "bubble.left.and.bubble.right",
                            description: Text("Ask a question about this request.")
                        )
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(request.messages, id: \.objectID) { message in
                                MessageBubble(message: message, isMine: isMine(message))
                            }
                        }
                        .padding()
                    }
                }
                // Start at the newest message.
                .defaultScrollAnchor(.bottom)
                // White in light mode; the app's usual deep neutral in dark mode.
                .background(colorScheme == .dark ? Color("TabBackground") : Color.white)

                composer
            }
            .navigationTitle(request.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            // Opening the conversation, or getting a new message while it's open,
            // counts as reading it.
            .onAppear {
                MessageReadTracker.shared.markRead(request, as: senderName, role: senderRole)
            }
            .onChange(of: request.messages.count) {
                MessageReadTracker.shared.markRead(request, as: senderName, role: senderRole)
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Message", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary, in: .rect(cornerRadius: 18))
                .onSubmit(send)

            Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                .labelStyle(.iconOnly)
                .font(.title)
                .disabled(!canSend)
        }
        .padding()
        .background(.bar)
    }

    private func isMine(_ message: RequestMessage) -> Bool {
        message.senderRole == senderRole && message.senderName == senderName
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        RequestMessage.create(
            in: context,
            request: request,
            senderName: senderName,
            senderRole: senderRole,
            text: text
        )
        draft = ""
    }
}

/// One message. The current user's messages sit on the right.
private struct MessageBubble: View {
    @ObservedObject var message: RequestMessage
    let isMine: Bool

    var body: some View {
        HStack {
            if isMine { Spacer(minLength: 48) }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                Text("\(message.senderName) · \(message.senderRole.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(message.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(isMine ? Color.white : Color.primary)
                    .background(
                        isMine ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary),
                        in: .rect(cornerRadius: 16)
                    )

                Text(message.sentAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            // Read each message as one item, e.g. "Sam, Village Member, Can you do 3pm?"
            .accessibilityElement(children: .combine)

            if !isMine { Spacer(minLength: 48) }
        }
    }
}
