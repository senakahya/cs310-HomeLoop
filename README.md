# HomeLoop

### CS310 Mobile Application Development — Group 20

HomeLoop is a Flutter application that brings shared shopping lists, kitchen inventory and household expenses together.

Developed as a course project at Sabancı University, the app is designed for students living together, couples and small families.

## Overview

People sharing a home often manage shopping, food and shared expenses in separate places. This can lead to duplicate purchases, forgotten food and confusion about who paid for what.

HomeLoop connects these tasks through a shared household workspace. Members will be able to manage a synchronised shopping list, track kitchen inventory and record shared expenses.

Once the core workflow works reliably, we plan to add receipt scanning, expiry reminders and recipe suggestions.

## Planned Features

### Core Features

- **Households and accounts**
  - Sign in, create a household or join using an invitation code.
  - Let the household creator manage membership and select the household currency.

- **Shared shopping list**
  - Add, edit and check off items.
  - Synchronise changes across household members’ devices.
  - Record who purchased each item.

- **Manual kitchen inventory**
  - Enter item names, quantities, storage locations and expiry dates.
  - Mark items as consumed or discarded.
  - Add items back to the shopping list.
  - Track purchases with different expiry dates as separate batches.

- **Expenses and balances**
  - Record purchases and household bills.
  - Split expenses equally among household members.
  - Calculate balances and suggest transfers to reduce the number of payments.
  - Record completed settlements.

### Features Planned After the Core Workflow

- **Receipt scanning and review:** Extract item names and prices from receipt photos, then let users correct and confirm the results before saving.
- **Expiry reminders:** Notify members about items approaching their confirmed expiry dates.
- **Recipe suggestions:** Suggest recipes using available ingredients, prioritising items approaching expiry.

### Optional Extensions

- Fridge-photo recognition
- Chore management
- Uneven expense splits
- Spending charts
- Food-waste statistics
- Barcode scanning

## Planned Technology Stack

| Technology | Planned Purpose |
|------------|-----------------|
| Flutter and Dart | Mobile interface and application logic |
| Firebase Authentication | User accounts and sign-in |
| Cloud Firestore | Household data storage and live synchronisation |
| Firebase Cloud Functions | Scheduled inventory checks |
| Firebase Cloud Messaging | Expiry notifications |
| Gemini API — under consideration | Receipt extraction and recipe generation |
| Google ML Kit — under consideration | On-device text recognition |

## Data and Main Workflows

### Household Data

Cloud Firestore will store household membership, shopping lists, inventory, expenses and settlements. Firestore listeners will provide live updates, and access rules will restrict household data to its members.

### Receipt Processing

1. The user photographs a receipt.
2. The app extracts item names and prices.
3. Extracted names are normalised using common product abbreviations and compared with unchecked shopping-list items.
4. The user reviews, corrects and confirms the extracted information and suggested matches.
5. The confirmed checkout updates the shopping list and inventory and creates one linked expense record.

Unmatched products can be added as new items. Existing inventory matches will offer a quantity update, while purchases with different expiry dates will remain separate batches.

Each checkout will have a unique identifier linking its inventory updates and single expense record. Saving will use an atomic database operation, and repeated submissions with the same identifier will not create additional records.

A receipt matching an existing purchase’s merchant, date and total will trigger a duplicate warning for review.

### Expiry Date Management

Users will enter the expiry date printed on each product’s packaging. The date can be left blank for products without one and edited when needed.

Purchases of the same product with different expiry dates will be tracked as separate batches.

### Reminders

A scheduled Firebase Cloud Function will run once a day and check the expiry dates of inventory items with a recorded expiry date.

Household members will receive notifications through Firebase Cloud Messaging 3 days and 1 day before an item’s expiry date.

On the expiry date, the item will be marked as expired, and members will be asked whether it was consumed or discarded.

Stored reminder status for each item and threshold will prevent duplicate notifications.

## Development Priorities

1. Establish authentication, households and shared navigation.
2. Implement the shared shopping list and manual inventory.
3. Implement expenses, balances and settlements.
4. Integrate and test the core workflow.
5. Add receipt scanning and mandatory review.
6. Add expiry reminders and recipe suggestions.
7. Consider optional extensions if time permits.

## Potential Challenges

- **Receipt accuracy:** Abbreviations, poor image quality and inconsistent layouts may produce incorrect results. Mandatory review and an abbreviation list will help address these errors.
- **API availability:** Manual entry will remain available when scanning fails or API access is unavailable.
- **Concurrent updates:** Firestore transactions and linked checkout records will help keep purchases, inventory and balances consistent.
- **Expiry data quality:** Missing or incorrectly entered dates may affect reminders. Users will be able to review and edit recorded dates.
- **Settlement calculations:** The app will use a straightforward approach that reduces transfers without claiming an absolute minimum.

## Team

| Member | Student ID | Step 1 Tasks | Development Responsibilities |
|--------|------------|--------------|------------------------------|
| Sena Kahya | 32450 | Coordination, README and final review | Household creation, membership/settings screens and shared navigation |
| Zişan Yeşil | 32587 | Firebase and database planning | Authentication and shared shopping-list screens, synchronisation and purchase updates |
| Fethiye Ebrar Güçlü | 32027 | Potential challenges | Receipt capture/review and recipe screens, extraction and matching logic |
| Sibel Çelen | 32629 | Data requirements | Expense, balance and settlement screens and calculation logic |
| Deniz Polat | 32476 | App overview and features | Inventory and expiry screens, stock updates and reminder integration |

Each member will own screens and application logic, including database integration and testing for their module.

All members will contribute to integration testing, code review and documentation.

**Step 1 Coordinator:** Sena Kahya

## Repository

[github.com/senakahya/cs310-HomeLoop](https://github.com/senakahya/cs310-HomeLoop)

## Run on Android

### Profile and household navigation

- On S06 (Home), tap the house icon or household name at the top left to open S07 (Household & members) directly.
- Tap the separate down arrow to switch between your households. The current household is checked. The same menu offers **Create a household** and **Join with a code**, even when you have only one home.
- Each household has its own members, invite code, currency, shopping list, inventory, expenses and settlements. Switching keeps each home's data and resets tab selections.
- The avatar at the top right opens Profile. Sign out lives there and returns to Login while keeping household membership and shared data.
- On S07, **Leave household** opens a confirmation explaining the loss of access to shopping, inventory and expenses. Cancel keeps the user in the household; confirming switches to another joined household, or opens household setup when none remain. The confirmation names that destination. Navigation history is cleared while the user stays signed in. Past expenses and open balances remain in household history; leaving does not settle or erase them. Rejoining with the home's invite code restores access to its data.
- Profile is also available from household setup so users can sign out after leaving.

Household management now uses Firestore through `HouseholdRepository` and
`HouseholdProvider`, following the shared schema in `docs/firestore_schema.md`.
Invitation codes are high-entropy tokens rather than the Step 2 six-digit codes.
The owner can refresh an invitation; it expires after 30 days.

The current security policy prevents an owner from leaving or transferring
ownership. S07 explains this and disables owner departure. Ordinary members can
leave, and owners can remove ordinary members. Membership and the user's private
household index are removed together; historical records remain untouched.

### Step 3 household integration status

Sena's screens S03, S04, S05 and S07 use the shared HouseholdProvider,
with loading, empty and error states, awaited actions and success/error feedback.
Household selection is saved in the private user's `activeHouseholdId` field.
The session bridge consumes Zişan's AuthProvider, and logout or household changes
clear old data and navigation, including stale Undo actions. The existing
AuthProvider registration in main.dart is preserved.

**Auth UI integration:** AuthService, AuthProvider and UserRepository are now
available on main. The existing login/signup screens still contain their Step 2
form-validation behavior and must be connected to AuthProvider.signIn/signUp by
the auth owner. Households use the actual authenticated UID and require an
existing valid `users/{uid}` profile. No demo identity is substituted.

Other teams' shopping, inventory, expense and recipe screens remain their Step 2
implementations at this integration point. A temporary `HomeStore.syncHouseholds` adapter
supplies real household metadata and empty per-household lists, without injecting
sample records. Those modules' persistence remains with their respective owners.
See [household integration notes](docs/household_integration.md) for the Provider
interface, Firestore paths, rules tests and the remaining team integration work.

### Recipes (Step 3)

Recipe ideas (S20), recipe detail (S21) and saved recipes read Firestore
through `RecipeRepository` and `RecipeProvider`:

- `recipes/{recipeId}` is the shared catalog. Signed-in users can only read it.
  It is filled once with the seed script below; the app never writes it.
- `users/{uid}/savedRecipes/{recipeId}` stores the recipes a user bookmarked
  (`savedAt` server time). Swipe a saved recipe to remove it.
- Suggestions compare the catalog with the household's Firestore inventory
  (`InventoryProvider`); "Add missing to shopping list" writes through
  `ShoppingProvider`.
- Home (S06) reads its cards from `ExpenseProvider`, `ShoppingProvider` and
  `InventoryProvider`, with loading and error states on each card.

Seeding the catalog (once per Firebase project):

```sh
python3 -m pip install firebase-admin
python3 tool/seed_recipes.py --dry-run
python3 tool/seed_recipes.py --key ~/Downloads/homeloop-service-account.json
```

Create the key in Firebase console → Project settings → Service accounts →
Generate new private key, and keep it outside the repository.

### Launch the app

Developed with Flutter 3.47.7 (stable). Open the repository root in Android
Studio and start an Android emulator from Device Manager. From the repository
root, run:

```sh
flutter pub get
flutter run
```
