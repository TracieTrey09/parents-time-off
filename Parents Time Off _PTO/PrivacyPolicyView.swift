import SwiftUI

/// The app's privacy policy, readable from the Profile tab.
///
/// This text describes what the app does today. Have it reviewed, keep it in step
/// with the app, and also host it at a public web address, since App Store
/// Connect asks for one.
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
                        Only what you give the app (and what Apple shares when you sign in, \
                        described below): your name and profile photo, the people in \
                        your village (names, and photos if you pick them from your contacts), PTO \
                        requests and responses, hours given and used, messages about requests, \
                        and calendar events you add.
                        """
                    )

                    section(
                        "Signing in",
                        """
                        You sign in with Apple. Apple gives the app a private identifier for you, \
                        and your name and email if you choose to share them. The app keeps the \
                        identifier in your device's Keychain to know you're signed in, and uses \
                        your name to fill in your profile. We don't receive or store them anywhere \
                        else, and there's no password. Signing out removes them from your device.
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
                        Your data is stored on your device and, when you're signed in to iCloud, \
                        in your iCloud account. It's shared only with the people you invite to \
                        your village. We don't run our own servers and can't see your data.
                        """
                    )

                    section(
                        "Your calendar",
                        """
                        If you choose Add to Calendar, the app adds that event or accepted \
                        request to your Calendar app. It has write-only access: it can add \
                        events but can't read anything already in your calendar. Once an item is \
                        in Calendar, it's managed there, and deleting your data in this app \
                        doesn't remove it.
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
                        responses, messages and upcoming accepted requests. Some are delivered \
                        through Apple's push notification service. You can turn them off in your \
                        profile or in Settings.
                        """
                    )

                    section(
                        "How long we keep it",
                        """
                        Your data stays until you delete it. We have no copy of our own to keep. \
                        Deleting the app removes the copy on your device, but the copy in your \
                        iCloud account stays until you choose Delete My Data or remove it in your \
                        iCloud settings.
                        """
                    )

                    section(
                        "Deleting your data",
                        """
                        In your profile, choose Delete My Data. A parent deleting their data \
                        removes the whole village. A village member deleting their data removes \
                        themselves from the village, along with their responses, messages and the \
                        hours they gave. This can't be undone.
                        """
                    )

                    section(
                        "Children",
                        """
                        This app is for parents and the adults who help them. It isn't directed \
                        at children, and we don't knowingly collect information from children.
                        """
                    )

                    // Written inline (not with section) so the email can be a tappable link.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Contact us")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Text("Questions about this policy or your data? Email [parents.time.off1@gmail.com](mailto:parents.time.off1@gmail.com).")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .background(Color("TabBackground"))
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
