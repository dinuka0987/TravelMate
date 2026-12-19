# Packing lists

The fourth bottom tab is Packing. Saved places remain available from Profile and
Home favorites; existing saved-place records and deep links are retained.

Search packing lists by list name or, for shared lists, the sharing friend's name.
Filtering updates while typing, ignores letter case and follows live list changes.
Clear packing search restores the full list. Search does not change stored data.

Creating a travel plan saves a linked packing list with the same name in the
same Firestore batch. Open it from **Packing** or **View packing list** inside
the plan. Use **View travel plan** to go back. The list follows the plan's title.
Deleting the plan detaches its packing list and keeps the checklist and any
packing collaborators. Previously created standalone lists stay in Packing.

Participant count is automatic and includes the owner and the registered
friends added to the packing list.

Each item has a name, category, quantity, calculation method, unit, optional notes
and packed state. Categories cover camping, transport, lighting, food, snacks,
clothing, health, documents and other items. No sample entries are inserted.

- Whole group: use the entered quantity unchanged.
- Per person: multiply the quantity by the participant count. For example, 0.5 kg
  of rice per person for five travelers becomes 2.5 kg.
- People per item: divide the participant count by capacity and round up. Five
  people need two four-person tents; nine people need three.

Adding or removing friends updates participant count and quantities immediately. Items calculated per
person or by capacity must be checked again; shared items retain their packed
state. Editing an item clears its packed state. Nothing is purchased or booked
through this checklist.

## Storage and security

`users/{uid}/packing_lists/{listId}` stores `title`, `participants`, optional
`planId` (empty string when unlinked), `deleting`, `createdAt`, `updatedAt`.
Items are separate documents at `items/{itemId}` with validated name, category,
quantity, mode, unit, notes, `packedFor` and timestamps. Providers subscribe to
Firestore changes and switch with the authenticated account. Writes require an
active owner or authorized friend profile and are blocked during account deletion.
No public contributor identities are introduced.

## Friends and linked plans

The owner opens **Add Friends** and selects a device contact or enters a mobile
number. Friends find the list in **Packing → Shared with you**. The screen shows
the saved contact name before adding and the TravelMate profile name once the
friend joins the list. Successful additions remain if another number fails,
so only failed entries need to be retried.

The owner can add/remove up to 20 friends, change the linked plan and delete the
list. Friends can edit items, packed state and list name. They
can view the linked travel plan (including notes, stops and route) but cannot
change it. A friend can leave a list. The backend derives participant count from
the owner plus actual membership on every add/remove/update. Duplicate additions
do not increase the count. Removing or leaving decrements it, with a minimum of
one for the owner. Adding a friend directly to a travel plan does not add them to
a separate packing list.

Existing manual counts are ignored when reading lists. They are normalized on
the next metadata save, sharing change or deletion. Packing checks use membership
count, including on legacy documents, so an old count cannot block item updates.
Firestore rules reject manually inflated or reduced counts.

Membership is bound to Firebase UIDs. Only the
owner can read the private members collection. Friends
see the owner's name through their private shared-list index. Direct client
membership, index or plan-grant writes are rejected by Firestore rules. Shared
data waits for a server-confirmed snapshot rather than replaying another account's
disk cache. Realtime Firestore subscriptions deliver authorized edits.

Server-owned `memberUids` on the list and `members/{friendUid}` describe access.
`users/{friendUid}/shared_packing_lists/{ownerUid}_{listId}` indexes shared lists;
`shared_plan_access/{ownerUid}_{planId}_{friendUid}` holds server-only linked-plan
grants. Grants track all contributing packing lists: removing one share preserves
plan access supplied by another. Changing the linked plan updates these grants
atomically. List deletion revokes shares before deleting content. Public places,
private account profiles and unrelated plans remain inaccessible to friends.

Plans also support direct view-only sharing through their Friends button. The
same grant document retains a `direct` flag, independently of packing-list IDs.
Removing a packing share preserves direct plan access; removing a direct share
preserves access supplied by another packing list. Direct shares appear under
Plans → Shared with you. Both forms of sharing use real verified accounts.

### Add friends by mobile number

On Android or iOS, open **Profile → Edit profile → Mobile discovery** and
verify the number. TravelMate links the number to the current Firebase account
and enables discovery after verification. The editable profile contact number
does not enable discovery. **Turn off discovery** prevents new phone lookups
without removing access to trips already shared.

In a plan or packing list, choose **Add Friends → Choose from contacts**. Select
a saved number in the device's contact picker. The app reads the selected name
and number without requesting access to the entire address book. Repeat to
select more contacts, or enter numbers manually. Enter a number with its country
code or use a local Sri Lankan mobile number. Separate multiple typed numbers
with commas or new lines. Phone lookup uses Firebase Auth and
the recipient's private discovery setting. Membership is stored by account ID,
and phone-based shares do not copy the recipient's number or email into the
trip. Saved device contact names are used only on the selection screen.

New email accounts require a mobile number. Google accounts and older profiles
without a valid number complete their private profile after sign-in. A stored
number is not proof of ownership: each sender needs a verified Firebase phone
claim, and each recipient must also opt in to mobile discovery. Users can still
sign in with email or Google and use private trips when SMS is disabled. Trip
plans appear under **Plans → Shared with you** and remain read-only for friends.

On Android and iOS, users can link or replace a verified number. On web,
first-time linking uses Firebase reCAPTCHA; change a verified number in the
Android or iOS app. Turning off discovery does not remove existing memberships.

For production setup:

1. Deploy the updated Firestore rules and Cloudflare Worker using the commands
   below. The Worker's existing Firebase Auth Viewer access supports this lookup.
2. Enable **Phone** under Firebase Authentication → Sign-in method. Configure
   the SMS region policy and the app verification setup for your platform. For
   Android, add the SHA-1 and SHA-256 fingerprints for the builds you use. For
   iOS, configure APNs and the reCAPTCHA callback; for web, authorize the
   deployed domain for reCAPTCHA. See the
   [Firebase phone authentication guide](https://firebase.google.com/docs/auth/flutter/phone-auth).
3. Real verification SMS requires [Firebase Blaze](https://firebase.google.com/docs/auth/limits).
   Screen and backend access default to off. After verification is ready,
   set the boolean `phoneSharingEnabled` to `true` on the existing
   Firestore `app_config/public` document. Preserve its other fields. This
   switches the sharing API to mobile numbers. Existing shares remain accessible.

The Auth and Firestore emulator integration test verifies linking a number to
an existing user, enforcing opt-in, and sharing with that user by number without
sending real SMS.

`cloudflare/src/packing_sharing.mjs` implements share/remove/update/begin-delete.
Friend lookup is limited to 100 attempts per owner per day. The existing service
identity needs `roles/firebaseauth.viewer`; `scripts/setup-packing-sharing.cjs`
sets this read-only permission without creating or exporting credentials.

Create/edit operations use transactions, so they require connectivity and show
errors without discarding form input. Stable IDs prevent duplicate creates when
retrying an interrupted response. Firestore may display previously cached data
offline; a completed save awaits backend acknowledgement.

Deleting a list first sets a permanent deletion flag to reject concurrent item
writes, then deletes item documents in batches and finally the list. If it is
interrupted, the list shows Finish deleting list to resume cleanup. Destructive
actions require confirmation. The existing trusted account-deletion operation
recursively deletes the user document, including nested packing lists/items.
`functions/packing-cleanup.js` also removes outgoing shares, inbound membership
emails, indexes and grants. It is wired into `deleteMyAccount`; deploy that updated
callable before enabling account deletion. Firebase Functions deployment remains
subject to the existing billing-disabled setup; the live sharing service uses
the existing Cloudflare Worker and does not require Functions deployment.

Rule changes live in `firestore.rules`. Run the Firestore emulator tests in
`functions/test/packing-rules.test.js` before deploying them with
`scripts/firebase.ps1 deploy --only firestore:rules --project travelmate-7be25`.
No new paid service, Flutter dependency or composite Firestore index is needed.
Deploy the existing Cloudflare Worker alongside these rules for sharing.

Flutter code is under `lib/features/packing` (domain, data and presentation).
`test/packing_test.dart` covers calculation, UI creation/editing/deletion,
participant changes, friend addition/removal, shared editing, view-only plans,
failed saves and layout with large text. Backend coverage includes
`functions/test/packing-sharing-rules.test.js`,
`cloudflare/test/packing-sharing.test.mjs` and
`cloudflare/test/packing-sharing.integration.test.mjs` (Auth + Firestore emulators).
## Packing item gestures

Main owned packing-list cards also open on tap, edit on right swipe, and delete
on left swipe after confirmation. Long-press to lift and reorder the list cards.
The optional private `listOrder` field persists the order. Up to 400 active lists
can be reordered atomically; filtering preserves hidden lists' positions.
Only the owner changes this order. Reordering is disabled while list deletion
needs to finish. Existing lists retain newest-first creation order until moved.

Tap an item to toggle its packed state and card highlight. Swipe right to edit,
or left to delete with confirmation. Long-press an item to lift and reorder it.
The lift shadow follows the rounded card. Screen readers also have edit, delete,
and reorder actions.

The optional `itemOrder` field on the private packing-list document stores up to
1,000 unique item IDs. Owners and current editors can reorder items; unrelated
accounts cannot. Lists being deleted cannot be reordered. Existing lists keep
their creation order until reordered, and new items append after ordered items.
Reordering a filtered category leaves hidden items in their existing positions.
Item documents and packed states are not rewritten during reordering.

