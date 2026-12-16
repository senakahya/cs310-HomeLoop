#!/usr/bin/env python3
"""Seeds the shared recipe catalog (Firestore collection `recipes`).

The Security Rules do not let the app write to `recipes` (see
docs/firestore_schema.md, section 3.9), so the catalog is filled once with
this script, which uses the Firebase Admin SDK.

Usage (from the repository root):

    python3 -m pip install firebase-admin
    python3 tool/seed_recipes.py --key ~/Downloads/homeloop-service-account.json

Create the key in the Firebase console:
Project settings -> Service accounts -> Generate new private key.
Keep the key file OUTSIDE the repository and never commit it.

Each recipe keeps the "id" from tool/recipes_seed.json as its document ID,
so running the script again updates the same documents instead of adding
copies. Add --dry-run to only check the file.
"""

import argparse
import json
import os
import sys

SEED_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "recipes_seed.json")
FIELDS = ("title", "minutes", "servings", "vegetarian", "ingredients", "steps")


def load_recipes(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    recipes = data["recipes"] if isinstance(data, dict) else data
    checked = []
    for entry in recipes:
        rid = entry.get("id")
        if not isinstance(rid, str) or not rid or "/" in rid:
            sys.exit(f"Recipe without a valid id: {entry!r}")
        ingredients = entry.get("ingredients") or []
        if not ingredients or not all(isinstance(i, dict) and i.get("name") for i in ingredients):
            sys.exit(f"Recipe {rid} needs ingredients with a name")
        if not entry.get("steps"):
            sys.exit(f"Recipe {rid} needs at least one step")
        document = {key: entry[key] for key in FIELDS if key in entry}
        checked.append((rid, document))
    return checked


def main():
    parser = argparse.ArgumentParser(description="Seed the HomeLoop recipe catalog.")
    parser.add_argument("--key", help="Path to the service account JSON (kept outside the repo)")
    parser.add_argument("--file", default=SEED_FILE, help="Seed file (default: tool/recipes_seed.json)")
    parser.add_argument("--dry-run", action="store_true", help="Only validate the seed file")
    args = parser.parse_args()

    recipes = load_recipes(args.file)
    print(f"{len(recipes)} recipes in {args.file}")
    if args.dry_run:
        for rid, doc in recipes:
            print(f"  {rid}: {doc['title']}")
        return
    if not args.key:
        sys.exit("Pass --key <service-account.json> (or use --dry-run).")

    import firebase_admin
    from firebase_admin import credentials, firestore

    firebase_admin.initialize_app(credentials.Certificate(os.path.expanduser(args.key)))
    db = firestore.client()
    batch = db.batch()
    for rid, doc in recipes:
        batch.set(db.collection("recipes").document(rid), doc)
    batch.commit()
    print(f"Wrote {len(recipes)} recipes to the 'recipes' collection.")


if __name__ == "__main__":
    main()
