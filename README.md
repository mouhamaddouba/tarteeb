# ترتيب (Tarteeb)

Personal plan dashboard: Flutter port of `tarteeb-reference.html`, for Web and Android, synced through Firebase (Google sign-in + Firestore, Spark plan).

- `lib/logic.dart`: port of the reference script (`index`, `eff`, `lateList`, `loadOf`, `suggestions`, `rebalance`, `report`, the copy texts, `bidi`, light markdown).
- `lib/store.dart`: state (Riverpod), local cache, Firestore sync.
- `lib/ui.dart`: the screen and bottom sheets.
- `assets/plan.json`: the plan used on first run.

Firestore: `users/{uid}/meta/active {planId}`, `users/{uid}/plans/{planId} {json, at}` (the plan as a JSON string, since Firestore can't store nested arrays), `users/{uid}/progress/{planId} {done, moved, at}`.

## Run

```sh
flutter pub get
flutter run -d chrome                               # web
flutter run -d chrome --dart-define=PREVIEW=true    # no sign-in, local only
flutter run                                         # Android device
```

## Build the APK

The App Check debug token (registered in the console for the Android app) lives in `secrets.json`, which is git-ignored:
`{"APPCHECK_DEBUG_TOKEN": "..."}`. Build with it, or "احسبلي" stops working once App Check is enforced.

```sh
flutter build apk --release --dart-define-from-file=secrets.json
# → build/app/outputs/flutter-apk/app-release.apk
```

## Deploy the web build to GitHub Pages

```sh
flutter build web --release --base-href /tarteeb/ --dart-define=RECAPTCHA_SITE_KEY=<site key>
cd build/web
git init -b gh-pages && git add -A && git commit -m "deploy"
git push -f https://github.com/mouhamaddouba/tarteeb.git gh-pages
cd ../..
```

Site: https://mouhamaddouba.github.io/tarteeb/

The `github.io` domain must be listed in Firebase Console → Authentication → Settings → Authorized domains.

## Firestore rules

```sh
firebase deploy --only firestore:rules
```
