import SwiftUI

/// The app's privacy policy, readable from the Profile tab.
///
/// This text describes what the app does today and what it will do once iCloud
/// syncing is on. Have it reviewed, keep it in step with the app, and also host
/// it at a public web address, since App Store Connect asks for one.
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Last updated: December 2026")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    section(
                        "What we collect",
                        """
                        Only what you give the app: your name and profile photo, the people in \
                        your village (names, and photos if you pick them from your contacts), PTO \
                        requests and responses, hours given and used, messages about requests, \
                        and calendar events you add.
                        """
                    )

                    section(
                        "Your contacts",
                        """
                        If you choose people from your contacts, the app only receives the \
                        contacts you select. It never reads your whole address book.
                        """
                    )

                    section(
                        "Where it's stored",
                        """
                        Your data is stored on your device. When iCloud syncing is on, it's also \
                        stored in your iCloud account and shared only with the people you invite \
                        to your village. We don't run our own servers and can't see your data.
                        """
                    )

                    section(
                        "Who can see it",
                        """
                        The parent and the village members they invite can see requests, \
                        responses, hours and messages in that village. Nobody else can.
                        """
                    )

                    section(
                        "What we don't do",
                        """
                        We don't sell your data, show ads, or track you across other apps and \
                        websites.
                        """
                    )

                    section(
                        "Notifications",
                        """
                        With your permission, the app sends notifications about new requests, \
                        responses, messages and upcoming accepted requests. You can turn them off \
                        in your profile or in Settings.
                        """
                    )

                    section(
                        "Deleting your data",
                        """
                        In your profile, choose Delete My Data. A parent deleting their data \
                        removes the whole village. A village member deleting their data removes \
                        their own information and responses. This can't be undone.
                        """
                    )
                }
                .padding()
            }
            .background(Color("ScreenBackground"))
            .navigationTitle("Privacy Policy")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    PrivacyPolicyView()
}
