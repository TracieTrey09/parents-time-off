# Parents Time Off: to-do list

Bundle ID: `traciewebster.parenttimeoff`
CloudKit container: `iCloud.traciewebster.parenttimeoff`

## Before the App Store (required)

- [ ] **Deploy the CloudKit schema to Production.** In the CloudKit Dashboard, choose Deploy Schema Changes for the container above. Without this, TestFlight and App Store builds can't sync or share.
- [ ] **Test with two iCloud accounts on real devices** (ideally through TestFlight):
  - [ ] invite, accept and join a village
  - [ ] sync in both directions
  - [ ] push notifications
  - [ ] a member leaving (Delete My Data)
  - [ ] the parent removing a member
- [ ] **Host the privacy policy at a public URL** and review the in-app text first.
- [ ] **Set up App Store Connect:** app record, App Privacy answers, age rating, category, description, keywords, support URL, screenshots.
- [ ] **Write reviewer notes** explaining how to try both roles (roles come from invitations). A demo mode or a test invite link is safest.
- [ ] **Archive, upload and run a TestFlight beta.** Raise the build number on every upload (currently 1.0, build 1).
- [ ] Optional: set `ITSAppUsesNonExemptEncryption` to NO to skip the encryption question on each upload.

## Design and polish

- [x] Check Home, Requests, Balance and Village in dark mode. Checked in previews with sample data; fixed the teal and orange small text. Still to look at in the running app: the sheets, event rows and request cards.
- [x] Unselected tab icons: now black (white in dark mode), selected tab is plum. Check on a device that the glass tab bar keeps the colors.
- [x] Home empty state ("No Events") now a compact message. Check it in the running app.
- [x] Requests: hint explaining why Send is disabled.
- [x] Profile: Deactivate Account and Delete My Data are now in separate sections, with Help between them.
- [x] Logo added to the invitation preview. Only applies to newly created invitations; test with real iCloud accounts.
- [x] Pre-fill the name field in onboarding. Only fills from a profile that synced from iCloud (iOS doesn't give apps the user's name).
- [x] Notifications step: explains how to turn notifications on in Settings if they were denied. Check the Open Settings button on a device.
- [x] Check the edit-request sheet's Save button. Same styling as the event sheet; not seen rendered.

## Product decisions to revisit

- [ ] Remove the Parent / Village Member picker from onboarding so new users default to Parent (deferred).
- [ ] Watch for "Sends to 1 in your village" appearing after Delete My Data. It couldn't be reproduced; Delete My Data now removes every record in the parent's store.
- [ ] Decide on the deployment target (currently iOS 27.0) and whether to keep the macOS and visionOS targets. Only iPhone has been tested.

## Housekeeping

- [ ] Push to GitHub. Remote `origin` is set to `https://github.com/TracieTrey09/parents-time-off.git`; you need to sign in first (personal access token with `repo` scope, or `gh auth login`).
- [ ] Test larger text (Settings > Accessibility > Display & Text Size > Larger Text) on a real device for Requests, Village, Balance and Profile.
- [ ] Test airplane mode, signed-out iCloud and first launch with no network.

## Done so far

- Versioned Core Data model (`Village.xcdatamodeld`)
- Join, leave and removal handling for villages
- Larger-text support in the calendar and onboarding
- Onboarding invites the village with a share link
- Brand design: ember icon and splash, logo palette, cream backgrounds, dark-mode accent
