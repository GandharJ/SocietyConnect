# SocietyConnect (step 1: login and visitor approval)

A guard registers a visitor, the resident approves or rejects, the guard records entry and exit.

## What you need
- .NET 10 SDK
- Flutter SDK
- Android Studio (for the Android SDK and an emulator)

Check them with `dotnet --version` and `flutter doctor`.

## 1. Start the backend
    cd backend/SocietyConnect.Api
    dotnet run

Leave this window open. It listens on port 5000.

## 2. Create the Android project files (first time only)
In a second window:

    cd mobile
    flutter create --platforms=android --org com.yourname .
    flutter pub get

This adds the `android` folder and keeps the code that is already there.

The local server uses plain HTTP, which Android blocks by default. Open
`android/app/src/debug/AndroidManifest.xml` and add this line inside `<manifest>`:

    <application android:usesCleartextTraffic="true" />

This applies to test (debug) builds only. Use HTTPS before releasing the app.

## 3. Run the app
    flutter run

- Emulator: keep the server address `http://10.0.2.2:5000`.
- Real phone: connect it to the same Wi-Fi as the computer and enter `http://<computer IP>:5000`
  (find the IP with `ipconfig`). If Windows asks about the firewall, allow private networks.

## Demo accounts (password `Demo@123`)
| Phone | Who |
|---|---|
| 9000000001 | Resident, flat A-101 |
| 9000000002 | Resident, flat A-102 |
| 9000000003 | Security guard |
| 9000000004 | Society admin (view only for now) |
| 9000000005 | Guard of a different society (sees nothing of yours) |

## Try it
Log in as the guard and add a visitor for A-101. Press back, log in as 9000000001 and approve.
Log back in as the guard, then check in and check out.

## Tests
With Python installed, stop the server, delete `data.json`, start the server again, then:

    python tests/smoke_test.py

## Not ready for real residents yet
- Data is stored in `backend/SocietyConnect.Api/data.json`, not PostgreSQL.
- Accounts are samples, created only in development mode. There is no registration yet.
- No HTTPS, push notifications or audit log.
- You have to log in again after closing the app.

## Next steps
1. PostgreSQL with Entity Framework Core
2. Admin: add flats and residents
3. Maintenance bills, complaints, notices
4. Push notifications, then payments
