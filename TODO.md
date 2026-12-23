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

- [ ] Check Home, Requests, Balance and Village in dark mode (only Profile was checked).
- [ ] Make the unselected tab icons orange. The glass tab bar ignores the color that was set, so this needs a different approach.
- [ ] Home empty state ("No Events") is partly hidden behind the tab bar.
- [ ] Requests: add a hint about why Send is disabled and what to do next.
- [ ] Profile: separate Deactivate Account and Delete My Data so they're harder to tap by accident.
- [ ] Add the logo to the invitation preview (currently a placeholder icon).
- [ ] Pre-fill the name field in onboarding.
- [ ] Notifications step: explain how to turn notifications on in Settings if they were denied.
- [ ] Check the edit-request sheet's Save button (only the event sheet was checked).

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
