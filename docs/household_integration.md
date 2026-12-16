# Household integration (Sena, Step 3)

## Delivered scope

S03/S04/S05/S07: create a household, join with an invite, list members, rename as
owner, remove ordinary members as owner, leave as ordinary member, and switch
between joined households. Owners can refresh/revoke invitations. The existing
Firebase rules and shared schema are used unchanged.

## Data contract

- `users/{uid}`: read the existing private profile. Only
  `activeHouseholdId` is updated by this module; signup/profile creation belongs
  to Zişan. The profile fields are `name`, `email`, `colorHex`,
  `activeHouseholdId`, `createdAt`.
- `users/{uid}/households/{hid}`: membership index with server `joinedAt`.
- `households/{hid}`: `name`, `currencyCode`, `currencySymbol`, `inviteCode`,
  `ownerId`, server `createdAt`. Household IDs are distinct from invite codes.
- `households/{hid}/members/{uid}`: `name`, `colorHex`, `isOwner`, server
  `joinedAt`, and `joinCode` for non-owner joins.
- `invites/{code}`: `householdId`, `createdBy`, `expiresAt`.

Creation atomically writes the home, owner member record, private index,
invitation and active selection. Joining resolves an exact invitation, reads
the user's own profile/index, and writes member/index/selection atomically. It
never reads a private household before gaining membership. Repeat joins preserve
join timestamps. Refreshing an invitation changes home metadata and replaces the
invite atomically. Members and indexes are removed together, without touching
historical financial records or another user's private profile.

Household listing watches the private index and then individual home documents;
collection-wide home queries are forbidden. Invites are 32-character random
base64url tokens, accepted in the rules' 22–64 character range. They expire after
30 days. Invalid/expired/revoked codes display a retryable message.

The v0.1 rules forbid owner departure, ownership transfer and currency changes.
The UI and repository respect this policy. Supporting those actions requires a
coordinated schema/rules decision, rather than a client-side workaround.

## Provider interface

```dart
final homes = context.watch<HouseholdProvider>();
final uid = homes.userId;        // actual Firebase UID, nullable
final householdId = homes.householdId; // actual home document ID, nullable
final members = homes.members;
```

The auth integration calls `bind(userId: uid)` when identity changes. The supplied
`AuthHouseholdSession` bridges the shared AuthProvider UID and sign-out;
it does not implement signup/login. `HomeLoopApp` accepts injected
`HouseholdProvider` and `HouseholdSession` instances for tests.

Feature providers should rebind to `householdId` when it changes and clear old
records/subscriptions before showing another scope. Cancelled async callbacks
must not repopulate a previous user/home. Use `isLoading`, `error`,
`membersLoading`, `membersError`, `isBusy`, and `actionError` for UI states.
Mutation methods return `Future<bool>` and report success only after commit.

Zişan's profile editor should update a user's `name` and `colorHex` in their
existing member documents in the same batch as the private profile edit. It must
preserve role and join fields. A missing profile shows an actionable setup error.
Do not create a profile from household code or use the prototype's hard-coded UID.

The temporary HomeStore adapter can be removed once the other modules consume
their own Providers. It supplies metadata but does not persist their feature data.

## Verification

Use JDK 25 for the combined Android/Firestore checks. Gradle 9.3.1 cannot run on
Java 11, and the current Firebase CLI also needs a recent Java runtime. Set
`JAVA_HOME` and prepend its `bin` directory to the command's PATH, or configure
your development environment to use a supported JDK. These are toolchain setup
steps, not changes to the Firestore access policy.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Rules checks use the actual `firestore.rules` in a local demo project. From
`test/firestore_rules`, run `npm ci`; from the repository root, with a Java
runtime supported by Firebase CLI:

```sh
npx firebase-tools emulators:exec --config firebase.test.json --only firestore --project demo-homeloop "npm --prefix test/firestore_rules test"
```

The tests cover profile schema, atomic creation/join/removal, idempotent joins,
index-based discovery, denied unrelated access, denied self-promotion, denied
owner departure/transfer, expired/revoked invites and collision rejection.
They do not deploy or change hosted rules or store records in the real project.

## Remaining team dependencies

Zişan's AuthService/AuthProvider/UserRepository are present on main (base
`aac9a65`). The main.dart AuthProvider registration is retained; household session
state and sign-out delegate to it through AuthHouseholdSession. The login/signup
screens still need their auth-owner integration with AuthProvider.signIn/signUp.
A valid signup profile is required before managing households. Inventory/shopping,
expenses and Home/recipes are separate teammates' features; their persistence is
outside this module.
