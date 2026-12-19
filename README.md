# HomeLoop

### CS310 Mobile Application Development, Group 20

HomeLoop is a Flutter application that brings shared shopping lists, kitchen inventory and household expenses together.

Developed as a course project at Sabancı University, the app is designed for students living together, couples and small families.

## Overview

People sharing a home often manage shopping, food and shared expenses in separate places. This can lead to duplicate purchases, forgotten food and confusion about who paid for what.

HomeLoop connects these tasks through a shared household workspace. Members will be able to manage a synchronised shopping list, track kitchen inventory and record shared expenses.

## Features

- **Accounts:** sign up and log in with email and password. The session is kept when the app is reopened, and users can edit their display name and avatar colour.
- **Households:** create a household, invite others with a code, manage members, leave a household and switch between several households. Each household has its own currency and its own data.
- **Shared shopping list:** add, edit and delete items, and confirm a purchase. Confirming marks the items as bought by a member and can record the total as a shared expense.
- **Kitchen inventory:** keep items by storage location (fridge, freezer, pantry), track batches with different expiry dates and mark stock as consumed or discarded.
- **Expenses and balances:** record shared expenses, see balances and suggested payments that reduce the number of transfers, and record payments between members.
- **Recipes:** recipe ideas based on what is in the kitchen, saved recipes, and adding missing ingredients to the shopping list.
- **Home:** a summary of balances, items to buy and items close to expiry.

Changes made by one member appear for the other members of the household right away.

## Technology

- **Flutter and Dart** for the mobile app
- **Firebase Authentication** for accounts
- **Cloud Firestore** for household data and live synchronisation, protected by security rules
- **Provider** for shared app state
- **SharedPreferences** for small local settings

## Data

All data is stored in Cloud Firestore. Each user has a private profile under their Firebase Auth user ID, and each household keeps its shopping list, inventory, expenses and payments in its own subcollections, readable only by its members. The recipe catalog is a shared collection that the app only reads; it was filled with `tool/seed_recipes.py`.

The full schema is described in [docs/firestore_schema.md](docs/firestore_schema.md) and the security rules are in [firestore.rules](firestore.rules).

## Project structure

```text
lib/
  models/      data models with conversion to and from Firestore
  services/    repositories that read and write Firebase and local settings
  providers/   shared app state (Provider)
  screens/     app screens, grouped by feature
  widgets/     reusable UI components
  theme/       colours, text styles and spacing
  routes/      named routes
docs/          Firestore schema and integration notes
tool/          recipe catalog seed script
test/          widget, unit and security rules tests
```

Screens never call Firebase directly. They work with model objects through providers, and providers use the repositories in `lib/services/`.

## Getting started

The app is developed with **Flutter 3.47.7 (stable)** and runs on an **Android emulator**.

1. Install Flutter and Android Studio, and start an Android emulator from Device Manager.
2. From the repository root, run:

```sh
flutter pub get
flutter run
```

The Firebase configuration files (`lib/firebase_options.dart` and `android/app/google-services.json`) are included in the repository and connect the app to the project's Firebase backend, so no extra setup is needed. Create an account on the Sign up screen to start.

To run the tests:

```sh
flutter test
```

## Team

| Member | Student ID | Area of the app |
|--------|------------|-----------------|
| Sena Kahya | 32450 | Households, membership and shared navigation |
| Zişan Yeşil | 32587 | Firebase setup, authentication and profile |
| Fethiye Ebrar Güçlü | 32027 | Home and recipes |
| Sibel Çelen | 32629 | Expenses, balances and purchase confirmation |
| Deniz Polat | 32476 | Kitchen inventory and shopping list |

## Repository

[github.com/senakahya/cs310-HomeLoop](https://github.com/senakahya/cs310-HomeLoop)
