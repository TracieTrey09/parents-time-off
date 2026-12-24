# App Review notes: Parents Time Off

Paste the block below into App Store Connect > App Review Information > Notes.
Fill in the two `[...]` placeholders first.

```
Parents Time Off helps a parent organize help from the people they trust
(their "village"). The parent sends PTO requests, village members accept or
decline them, and accepted requests appear on a shared calendar. Hours that
members give are used up when they accept.

SIGN-IN
No account or password. The app uses the device's iCloud account to store and
share data (no servers of ours). The demo below does not use iCloud at all.

QUICKEST WAY TO SEE EVERYTHING: THE DEMO
On the first screen, tap "Try a Demo". The whole app opens on sample data:
- A banner at the top says "Demo" and shows which side you are viewing.
- Tap "View as Village Member" in the banner to see the village member side
  (accepting or declining requests, giving hours, messaging). Tap "View as
  Parent" to switch back.
- Tap "Exit Demo" to return to the first screen. Nothing from the demo is saved
  and it never touches real data or iCloud.
Switched off inside the demo: inviting people, Add to Calendar, reminders and
Delete My Data, because they act outside the app.

THE PARENT SIDE, STEP BY STEP (real or demo)
1. Home: a month calendar and an agenda. Tap + to add an event.
2. Requests: enter a name, choose start and end times, tap Send. It goes to
   everyone in the village and can be edited until someone accepts.
3. Balance: hours given by village members and hours used.
4. Village: the people who receive requests. In the real app the parent adds
   people by name or invites them with an iCloud invitation link.
5. Profile: notifications, Deactivate Account, Privacy Policy, Delete My Data.

THE VILLAGE MEMBER SIDE IN THE REAL APP
Village members join by tapping an invitation link from the parent, which needs
a second iCloud account on a second device. This is why we provide the demo.
In setup, please choose "Parent". Choosing "Village Member" without an invitation
works, but gives an empty personal village with no parent, so use the demo to see
the village member side.

PERMISSIONS (all optional)
- Notifications: asked at the end of setup.
- Calendar: write-only, asked the first time you choose Add to Calendar.
- Contacts: only the system picker, to choose people; the app never reads the
  whole address book.
- Photos: the system photo picker, for a profile photo.

PRIVACY
The privacy policy is in Profile > Privacy Policy and at [PUBLIC URL].
Delete My Data in Profile removes the user's data.

CONTACT: [name], parents.time.off1@gmail.com, [phone]
```

## Before submitting

- Replace `[PUBLIC URL]` with the hosted privacy policy (it must match the in-app text).
- Replace the contact line.
- Walk through the demo once on a real device or simulator: Try a Demo, View as Village
  Member, View as Parent, Exit Demo. It has been built and previewed but not tapped through.
- The Parent / Village Member picker stays in onboarding; the notes above tell reviewers to choose Parent and to use the demo for the member side (checked: Village Member without an invitation works but gives an empty personal village).
