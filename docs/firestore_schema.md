# HomeLoop — Common Firestore schema (Step 3)

**Group:** 20 · **Coordinator:** Zişan Yeşil  
**Firebase project:** `homeloop-47cad` · **Database:** `(default)`  
**Version:** 0.1 — proposed team contract; review before implementation and rules deployment.

This document maps the existing Step 2 Dart models and `HomeStore` behavior to Cloud Firestore. It defines interfaces between team members, not feature implementations. Step 3 requires typed models, conversion methods, persistent CRUD, user-specific access, Provider, and data access outside widgets. No dummy collections need to be created in the console.

## 1. Collection paths and ownership

```text
users/{uid}                                  Zişan / Sena
  households/{householdId}                   Sena (membership index)
  savedRecipes/{recipeId}                    Ebrar
households/{householdId}                     Sena
  members/{uid}                              Sena / Zişan (display fields)
  inventory/{itemId}                         Deniz
  shoppingItems/{itemId}                     Deniz / Sibel / Ebrar
  expenses/{expenseId}                       Sibel
  settlements/{settlementId}                 Sibel
recipes/{recipeId}                           Ebrar
invites/{inviteCode}                         Sena
```

Household-scoped collections are subcollections of a single household document. They are not top-level collections. Users can belong to multiple households. `members` is the source of truth for household authorization; the per-user membership index is for discovery only.

## 2. Shared conventions

- All names are case-sensitive and use camelCase as written below.
- User and member document IDs are Firebase Authentication UIDs. Other entity document IDs use Firestore-generated IDs, except invite code IDs and reference IDs such as saved recipe IDs and membership indexes.
- Obtain the model's `id` from `DocumentSnapshot.id`; do not duplicate it as a document field. Embedded inventory batch IDs are stored explicitly and must be unique within the item.
- All references are string IDs, not display names. A household ID is separate from its invite code. Extend the `Household` model with a document ID; extend `Settlement` with a document ID if needed for record operations.
- Store dates as Firestore `Timestamp` (Dart `DateTime` after conversion). Use server timestamps for creation/join/save times; allow pending server timestamps in model decoding.
- Store quantities and amounts as Firestore numbers; parse with `num.toDouble()` when a Dart double is required. Amounts are in the household currency; round monetary calculations to minor units consistently. No currency conversion is implied.
- Store enums by their Dart `.name` strings, not numeric indexes. Color strings are six hex digits without `#`.
- Fields are required unless marked nullable or optional. For nullable fields use explicit `null` when no value exists. Readers must handle missing/null/invalid legacy values without crashing; do not invent authorization or financial values as fallback.
- Fixed category, currency and unit options can remain constants. Demo data must be stored in Firestore, not injected into the live UI.

## 3. Document definitions

### 3.1 `users/{uid}` — private user profile

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Non-empty display name |
| `email` | string | Account email; never a password |
| `colorHex` | string | e.g. `E07A5F` |
| `activeHouseholdId` | string or null | Selected household; must be a current membership if non-null |
| `createdAt` | timestamp | Server creation time |

Sena creates the document during signup. Zişan reads the profile and updates `name` and `colorHex` only (partial update; do not overwrite email or household state). Each user reads only their own private profile. Other household members see the limited display data in the member documents below.

### 3.2 `users/{uid}/households/{householdId}` — membership index

| Field | Firestore type | Notes |
|---|---|---|
| `joinedAt` | timestamp | Server join time |

The document ID identifies the household. Maintain this index together with the matching membership document in the same atomic operation. Do not use the index alone to grant access. A user lists their own index, then reads the corresponding household documents.

### 3.3 `households/{householdId}` — household metadata

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Household name |
| `currencyCode` | string | `TRY`, `EUR`, `USD`, `GBP` |
| `currencySymbol` | string | Corresponding display symbol |
| `inviteCode` | string | Active invite code; distinct from household ID |
| `ownerId` | string | Owner's Firebase UID |
| `createdAt` | timestamp | Server creation time |

Only current members can read the household; owner manages household metadata and invitations. Proposed default: owner cannot leave until ownership is transferred (or a separately agreed deletion flow exists). Do not silently change the currency of existing expenses.

### 3.4 `households/{householdId}/members/{uid}` — membership and display data

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Copy of user's display name |
| `colorHex` | string | Copy of user's avatar color |
| `isOwner` | boolean | Must agree with household `ownerId`; UI role flag |
| `joinedAt` | timestamp | Server join time |
| `joinCode` | string, optional | Invitation proof for a non-owner joining; owner creation does not require it |

The UID is the document ID. Membership existence is authoritative for access. `isOwner` is not a client-editable privilege; use household `ownerId` for owner authorization. Members may read the household roster. Profile edits must synchronize the user's display fields in their existing member documents (prefer an atomic batch for this small project); do not give profile editing permission to create memberships or modify roles. Confirm this shared workflow with Sena before coding. Leaving/removal deletes the membership and corresponding user index; historical expense IDs remain intact.

### 3.5 `households/{householdId}/inventory/{itemId}` — inventory

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Product name |
| `unit` | string | Existing inventory unit options |
| `location` | string | `fridge`, `freezer`, `pantry` |
| `batches` | array of maps | Each entry uses the fields below |

Each batch: `id` (string), `quantity` (number, positive), `expiry` (timestamp or null). `totalQuantity` and `nextExpiry` are calculated by the Dart model, not stored. Concurrent stock updates should use transactions or equivalent conflict-safe operations. The consumed/discarded actions update stock and remove an empty item as in Step 2; separate consumption history is not required by the supplied task allocation.

### 3.6 `households/{householdId}/shoppingItems/{itemId}` — shopping list

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Item name |
| `quantity` | number | Positive quantity |
| `unit` | string | Existing shopping unit options |
| `addedById` | string | Creator UID |
| `isPurchased` | boolean | Defaults to false |
| `boughtById` | string or null | Buyer UID |
| `purchasedOn` | timestamp or null | Purchase date |
| `createdAt` | timestamp | Server creation time; supports stable ordering and Undo |
| `purchaseExpenseId` | string or null | Optional purchase-to-expense link; confirm with Sibel |

Deniz owns CRUD and Undo. Ebrar adds missing recipe ingredients using the same shopping data contract. Sibel owns purchase confirmation and its related expense creation. If Undo restores a deleted item, reuse its original document ID and fields.

### 3.7 `households/{householdId}/expenses/{expenseId}` — expenses

| Field | Firestore type | Notes |
|---|---|---|
| `title` | string | Expense title |
| `amount` | number | Positive amount in household currency |
| `paidById` | string | Payer UID |
| `date` | timestamp | Expense date |
| `category` | string | `groceries`, `bills`, `internet`, `cleaning`, `other` |
| `addedById` | string | Creator UID |
| `participantIds` | array of strings | Proposed: snapshot of UIDs sharing the expense |

Existing Step 2 logic splits among the current members. The proposed participant snapshot prevents earlier expenses changing when users join/leave; Sibel and Sena must confirm the policy for former-member balances and rounding before implementation. Do not store computed balances or suggested payments as independent records. Purchase confirmation should mark shopping records and create the corresponding expense atomically, with a duplicate-confirmation guard.

### 3.8 `households/{householdId}/settlements/{settlementId}` — recorded payments

| Field | Firestore type | Notes |
|---|---|---|
| `fromId` | string | Payer UID |
| `toId` | string | Recipient UID, distinct from payer |
| `amount` | number | Positive recorded payment |
| `date` | timestamp | Payment date |

HomeLoop records payments made outside the app; it does not transfer money. Balances and suggested payments are derived from expenses and settlements. Preserve historical references even if a member leaves. Sibel owns calculation and settlement implementation.

### 3.9 `recipes/{recipeId}` — shared recipe catalog

| Field | Firestore type | Notes |
|---|---|---|
| `title` | string | Recipe title |
| `minutes` | integer | Preparation time |
| `servings` | integer | Positive serving count |
| `vegetarian` | boolean | Dietary indicator |
| `ingredients` | array of maps | Each has `name` (string), `amount` (number), `unit` (string) |
| `steps` | array of strings | Ordered cooking instructions |

Signed-in users may read the catalog; normal app clients must not overwrite the global catalog. Ebrar seeds it using an authorized console or seed tool; never commit Admin SDK private keys. Recipe matches are derived locally from the active household inventory and catalog.

### 3.10 `users/{uid}/savedRecipes/{recipeId}` — personal saved recipes

| Field | Firestore type | Notes |
|---|---|---|
| `savedAt` | timestamp | Server save time |

The document ID is the recipe catalog ID. Only the signed-in owner can read/write these documents. Adding/removing a saved recipe does not mutate the catalog.

### 3.11 `invites/{inviteCode}` — invitation lookup

| Field | Firestore type | Notes |
|---|---|---|
| `householdId` | string | Target household ID |
| `createdBy` | string | Owner UID |
| `expiresAt` | timestamp | Expiry time |

Proposed security design: use high-entropy, cryptographically random codes rather than the prototype's sequential six-digit codes (coordinate UI changes with Sena). Create/rotate invites atomically with household metadata and reject collisions. Allow signed-in exact-document lookup of unexpired invites, not collection listing; keep private household details out of invite records. Joining requires an authenticated user, a valid active invite matching the target household, and an atomic creation of their membership and index; never allow arbitrary self-membership. Expiration is checked by rules, not just by the UI. Owner manages revocation and rotation.

## 4. Security rules contract (implementation pending)

| Path | Normal client access |
|---|---|
| `users/{uid}` | Own document only; validated field updates |
| `users/{uid}/households/*` | Own reads; validated atomic membership lifecycle writes by permitted actors |
| `users/{uid}/savedRecipes/*` | Own read/write |
| `households/{hid}` | Member reads; owner-managed writes and authenticated atomic creation |
| `households/{hid}/members/*` | Member reads; validated join/leave/removal; self display-field updates only; no self-promotion |
| Household inventory/shopping/expenses/settlements | Current members only; validate fields and relevant UID references |
| `recipes/*` | Signed-in read; no normal-client write |
| `invites/*` | Signed-in exact get for active valid invites; no list; validated owner writes |
| All other paths | Deny |

Security Rules must explicitly cover subcollections, verify `request.auth.uid`, distinguish owner from member, and use `getAfter()`/atomic validation where membership and index changes must agree. A UI check, a Provider, or a client API key is not an authorization boundary. Do not deploy permissive test-mode rules. Detailed rules and allow/deny verification are a separate coordinator task.

## 5. Shared Flutter integration contract

- UI -> Provider -> Service/Repository -> Firebase. Widgets do not directly access Firebase.
- Sena's authentication state supplies the signed-in UID; household state supplies the active household ID. Never use the hard-coded `sena` ID or invite code as a household document ID.
- Household feature Providers subscribe to the active household's Firestore streams. On household switch or logout, cancel old subscriptions and clear old data before listening to the new scope. Handle async callbacks from obsolete scopes safely.
- Each data-loading screen handles loading, empty, and error states, and user actions show success/error feedback. Await writes and do not report success on failure.
- Each owner implements `fromMap` / `toMap` and services/Providers for their own models. Shared model/Provider interfaces are agreed before changes to `main.dart` or `HomeStore` to avoid merge conflicts.
- Deniz owns the persistent inventory filter using SharedPreferences. It is local preference data, not a new Firestore collection.
- The Home screen consumes shared feature Providers rather than creating duplicate persisted summaries.

## 6. Cross-feature decisions to confirm before finalizing v1

| Owner(s) | Decision |
|---|---|
| Sena + Zişan | Signup profile defaults, invitation format and validation, atomic member/index writes, profile display-field synchronization, owner leave behavior |
| Sena + Sibel | Participant snapshots, former-member balance policy, currency/rounding policy |
| Deniz + Sibel | Shopping purchase fields, transaction behavior, duplicate confirmation protection |
| Deniz + Ebrar | Add-missing-ingredients behavior and shared shopping service interface |
| Ebrar + Zişan | Authorized recipe/demo seed method; personal saved recipes |
| All | Exact paths, field types, model IDs, Provider lifecycle and common integration boundaries |

The above additions (invite format, membership index, participant IDs, purchase linkage, profile sync, and related policies) are proposed architectural choices, not extra requirements explicitly imposed by the course. Confirm them with the owners before locking the schema. Keep Firebase production rules in place until the next step.

## 7. References

- CS310 Project Step 3, sections 3.1–3.4, Submission and Teamwork (course document).
- Existing HomeLoop Step 2 models in `lib/models/` and `lib/data/home_store.dart`.
- Firebase data model: https://firebase.google.com/docs/firestore/data-model
- Firebase rules conditions: https://firebase.google.com/docs/firestore/security/rules-conditions
- Firebase transactions: https://firebase.google.com/docs/firestore/manage-data/transactions
