# Edox Mobile

Flutter mobile app for PRAX Construction ERP. Indent, DLR, Daily Progress and Job
Achievement are entered here; every other module is view only.

## Setup

1. **Install Flutter** — https://flutter.dev/docs/get-started/install
2. **Clone & install deps**
   ```bash
   git clone https://github.com/dishaanhitechit-hub/erp_mobile
   cd erp_mobile
   flutter pub get
   ```
3. **Backend URL** is pre-configured to `https://132.154.156.82/api` in `lib/config/api.dart`
4. **Run**
   ```bash
   flutter run
   ```

## New release: build the package for Google Play

1. Raise the version in `pubspec.yaml`, e.g. `version: 1.2.0+4` → `1.2.1+5`, and put
   the first part in `ApiConfig.appVersion` (`lib/config/api.dart`) too. The number
   after `+` must be higher than every one uploaded before: look at the highest
   version code in Play Console → App bundle explorer. Builds made by GitHub
   Actions use 101 and up.
2. For calls and messages to reach a minimised app, `android/app/google-services.json`
   must be there (from Firebase; not in git). Without it the build works, without push.
3. Test, build and open the folder with the package:

   ```bash
   flutter test && flutter build appbundle --release && open build/app/outputs/bundle/release
   ```

4. Play Console → Edox → Testing or Production → Create new release → upload
   `app-release.aab` → write what is new → review → roll out.

Signing uses `android/key.properties` and `~/prax-erp-keys/upload.jks`, which are only
on this Mac. Keep a safe copy: every update must be signed with the same key.

To install on one phone without Play: `flutter build apk --release`, then send
`build/app/outputs/flutter-apk/app-release.apk`.

A push to `master` can also build and upload by itself: see `docs/PLAY_STORE_SETUP.md`.

## Modules

The app follows the web ERP's menu, endpoints and permissions. A user sees a module
only with `<key>.VIEW`, `.EDIT` or `.APPROVER` in the chosen project, plus the pages
everyone opens for themselves (reback and delete requests).

| Where | What |
|-------|------|
| `lib/config/module_registry.dart` | every module: endpoint, fields shown, tabs, filters |
| `lib/config/access_control.dart` | who sees what; editing switches |
| `lib/screens/common/` | the shared list, record, report and tab screens |
| `lib/screens/entry/` | entry forms, and Edit / Submit / Approve on a record |
| `lib/screens/native/` | hand-built screens (approvals, assets, inventory, traceability) |

Not in the app on purpose: Event Themes, Historical Posting, HRMS and MIS (tasks,
follow-ups, sprints and call reminders have an app of their own).

To open another module for entry: build its form in `screens/entry`, add it to
`entryBases` and `openEntryForm`, and its key to `AccessControl.editableOnMobile`.

A module without an endpoint, tabs or screen in `module_registry.dart` shows as
"Coming soon": today Extra Work, Vendor Liability and Rental & Utilization, which have no data behind them in the ERP yet.
My Approvals shows only to people who approve something in at least one project.

## Quick access

`services/quick_access.dart` picks the eight modules at the top of Home: pins, My
Approvals for approvers, what is opened often (counts halve every two weeks), the
entry modules, what was opened once, then common ones.

## Lists

Lists load 25 records at a time (`?page=&limit=`) and fetch the next page while scrolling.
Search and status filters load the full list once, then work on the phone.

## Design

`lib/theme/app_theme.dart` holds the colour presets (six light, three dark)
and the type scale. A test checks that every preset is readable.
Sections are flat and full width: no shadows, gradients or blur, and no fonts downloaded
at runtime. That is what keeps scrolling smooth on low-end phones.

## Chat files

Photos, videos and documents can be sent from a chat (same types and 25 MB limit as the
server's `chatting/media_service.py`). Pictures are made smaller by Android before they go;
documents are copied piece by piece by `MainActivity.kt`, never held in memory. A picture
somebody sent is fetched when it is tapped and kept on the phone (`ChatPictures`) for 30 days. The sender can delete a file: it goes from the server too and the
message says when.

The message list grows from one message in both directions, so nothing that is added moves what is
being read. Search (words, dates) runs on the server, 30 results at a time.

## Offline

Every answer is saved on the phone, and Profile > Sync for offline downloads
all of a project's modules. `offline_sync.dart` must ask for exactly what the
screen asks for, or the saved copy is not found: when a screen's request
changes, change it there too. Reports share `report_params.dart` for this.

## Notifications

`notification_links.dart` decides what a notification opens, for the phone's
tray and the Alerts tab alike. Web addresses are matched to modules in
`config/web_paths.dart`. Without `android/app/google-services.json` there is no
push: the app then checks by itself, every 15 minutes when it is closed. Android 15
and newer cut the network of a minimised app, so there a call rings only through push.

## Calls

Calls go phone to phone. On mobile data they usually need a relay: `TURN_HOST` and
`TURN_SECRET` on the backend (`.env.turn.example`). `OngoingCallService` keeps the
microphone on while the phone is locked; the Play Console asks to declare its
foreground service types (microphone, camera) at the next upload.

## Testing against a local backend

```bash
flutter run --dart-define=ERP_API=http://10.0.2.2:5099
```
