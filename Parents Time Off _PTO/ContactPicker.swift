import SwiftUI
#if os(iOS)
import ContactsUI
#endif

/// A person chosen from the phone's contacts: their name, photo, and first email
/// and phone number.
struct PickedContact: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let imageData: Data?
    var email = ""
    var phone = ""
}

/// "Choose from Contacts" button. Opens the system contact picker, which only
/// gives the app the contacts the person selects, so no contacts permission is
/// needed. The picker is iOS-only, so on other platforms this shows nothing.
struct ChooseFromContactsButton: View {
    /// Called with everyone selected in the picker.
    let onPick: ([PickedContact]) -> Void

    @State private var showPicker = false

    var body: some View {
        #if os(iOS)
        Button("Choose from Contacts", systemImage: "person.crop.circle.badge.plus") {
            showPicker = true
        }
        .sheet(isPresented: $showPicker) {
            ContactPickerRepresentable(onPick: onPick)
                .ignoresSafeArea()
        }
        #else
        EmptyView()
        #endif
    }
}

#if os(iOS)
/// Wraps the UIKit contact picker. Implementing the plural `didSelect` delegate
/// method lets people pick several contacts at once.
private struct ContactPickerRepresentable: UIViewControllerRepresentable {
    let onPick: ([PickedContact]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: CNContactPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, finish: { dismiss() })
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onPick: ([PickedContact]) -> Void
        let finish: () -> Void

        init(onPick: @escaping ([PickedContact]) -> Void, finish: @escaping () -> Void) {
            self.onPick = onPick
            self.finish = finish
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            onPick(contacts.compactMap(Self.pickedContact(from:)))
            finish()
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            finish()
        }

        /// Name, photo, email and phone from a contact. Skips contacts with no name.
        private static func pickedContact(from contact: CNContact) -> PickedContact? {
            let name = (CNContactFormatter.string(from: contact, style: .fullName) ?? "")
                .trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }

            // Shrink the photo the same way as profile photos.
            var imageData: Data?
            if contact.isKeyAvailable(CNContactThumbnailImageDataKey),
               let data = contact.thumbnailImageData {
                imageData = ProfileImage.thumbnailData(from: data)
            }

            let email = contact.isKeyAvailable(CNContactEmailAddressesKey)
                ? (contact.emailAddresses.first?.value as String? ?? "")
                : ""
            let phone = contact.isKeyAvailable(CNContactPhoneNumbersKey)
                ? (contact.phoneNumbers.first?.value.stringValue ?? "")
                : ""
            return PickedContact(name: name, imageData: imageData, email: email, phone: phone)
        }
    }
}
#endif
