# Parents Time Off: to-do list

Bundle ID: `traciewebster.parenttimeoff`
CloudKit container: `iCloud.traciewebster.parenttimeoff`
Deployment target: iOS 27.0 (decided; kept at 27.0)

## 1. Code changes still to make

- [x] Privacy policy: Contact section added (parents.time.off1@gmail.com). Use the same address for the support page and the reviewer notes.
- [x] Privacy policy: "Children" section added (not directed at children).
- [x] Privacy policy: "How long we keep it" section added (data stays until deleted; the iCloud copy stays after deleting the app).
- [ ] Privacy policy: have the final wording reviewed before publishing.
- [x] Keep the Parent / Village Member picker in onboarding (decided: it explains to people which role they have).
- [x] Tried Village Member in onboarding without an invitation (iPhone 17 simulator): it works with no dead end. The person becomes a one-person local village (e.g. "Sam"), Requests is empty ("Requests sent to you will show up here"), Balance has a stepper on their own row, Profile shows Village Member. Nothing connects to a real parent until they accept an invitation. Add a line about this to the reviewer notes.

## 2. Checks to run on a simulator or device

- [ ] Tap through the demo: Try a Demo, View as Village Member, View as Parent, Exit Demo. Afterward confirm real data, role and reminders are unchanged, and that the demo works while signed out of iCloud.
- [ ] Dark mode in the running app: the event and request sheets, Home event rows and request cards (only previewed screens were checked).
- [ ] On a real device: tab bar icon colors (black, white in dark mode; selected tab plum), the Open Settings button on the notifications step, and the Home empty state.
- [ ] Larger text (Settings > Accessibility > Display & Text Size > Larger Text) on Requests, Village, Balance and Profile.
- [ ] Airplane mode, signed-out iCloud and first launch with no network.

## 3. Before it can be submitted (needs your accounts)

- [ ] **Deploy the CloudKit schema to Production.** In the CloudKit Dashboard, choose Deploy Schema Changes for the container above. Without this, TestFlight and App Store builds can't sync or share.
- [ ] **Create the App Store Connect app record.**
- [ ] **Host the privacy policy and a support page at public URLs.** The web-ready copy is `PRIVACY_POLICY.md`; it must stay identical to the in-app text in `PrivacyPolicyView.swift`.
- [ ] **Test with two iCloud accounts on real devices** (ideally through TestFlight):
  - [ ] invite, accept and join a village (check the logo shows in the invitation preview; it only applies to newly created invitations)
  - [ ] sync in both directions
  - [ ] push notifications
  - [ ] a member leaving (Delete My Data)
  - [ ] the parent removing a member
- [ ] **Fill in App Store Connect:** App Privacy answers, age rating, category, description, keywords, support URL, screenshots.
- [ ] **Finish the reviewer notes** in `REVIEWER_NOTES.md`: fill in the public URL and contact, then paste into App Review Information.
- [ ] **Archive, upload and run a TestFlight beta.** Raise the build number on every upload (currently 1.0, build 1).
- [ ] Optional: set `ITSAppUsesNonExemptEncryption` to NO to skip the encryption question on each upload.

## 4. Decisions

- [x] Deployment target stays at iOS 27.0.
- [x] macOS and visionOS dropped: the app now builds for iPhone and iPad only (Supported Platforms `iphoneos iphonesimulator`, device family 1,2). iPad hasn't been tested.
- [ ] In Xcode, remove the stray "Parent Time Off.xcodeproj" entry that references the project itself (left from the nested copy; it still builds, but it can confuse archiving). Select it in the Project navigator, press Delete, and choose **Remove Reference** (not Move to Trash).
- [ ] Watch for "Sends to 1 in your village" appearing after Delete My Data. It couldn't be reproduced; Delete My Data now removes every record in the parent's store.
- [x] Pushed to GitHub (public): https://github.com/TracieTrey09/parents-time-off. Pushed through GitHub Desktop; command-line git is not signed in.

## Done so far

- Versioned Core Data model (`Village.xcdatamodeld`)
- Join, leave and removal handling for villages
- Larger-text support in the calendar and onboarding
- Onboarding invites the village with a share link
- Brand design: ember icon and splash, logo palette, cream backgrounds, dark-mode accent; brand colors in the asset catalog with dark-mode text variants
- Design and polish pass: Home empty state, Requests Send hint, Profile Deactivate / Delete separation, onboarding name pre-fill, notifications Settings hint, tab icon colors, logo in the invitation preview, populated previews
- Privacy policy updated to match the app (delete scope, Add to Calendar, iCloud storage, push notifications)
- Demo mode (Try a Demo) on its own in-memory store, with the real-data actions switched off
- Draft App Review notes (`REVIEWER_NOTES.md`)
- Deployment target tried at iOS 17.0 (it built), then kept at iOS 27.0
- Walkthrough on an iOS 27 simulator: onboarding, notifications-denied hint, demo (start, switch role, exit), privacy policy contact link
- Warm grey (#EFEDEC) background on the tab screens, so the white cards stand out
- Pushed to GitHub
- macOS and visionOS dropped (iPhone and iPad only)
