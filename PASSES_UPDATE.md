# QR visitor passes update

## How it works
- A resident creates a pass for an expected guest: name, dates (up to 31 days), and how many entries (1 to 20).
  The app shows a QR code and a 6-digit code, and "Copy details to send" puts a message on the clipboard to paste into WhatsApp.
- The guard taps the scanner icon at the top, scans the QR (or types the 6-digit code), sees who it is for and
  whether it is still valid, and taps **Check in**. The guest then appears as a normal visit that the guard can check out.
- A pass only works inside its dates, only in the right society, only until its entries are used, and not after the
  resident cancels it.

## Apply
1. Unzip over your project folder (replace files). New backend file: `Passes.cs`. New app screens: passes, new pass,
   pass detail, gate pass, scanner.
2. Add the two Flutter packages (this picks versions that suit your Flutter):

        cd mobile
        flutter pub add qr_flutter mobile_scanner

3. Allow camera use: open `mobile\android\app\src\main\AndroidManifest.xml` and add this line inside `<manifest>`,
   next to the other `uses-permission` lines or above `<application`:

        <uses-permission android:name="android.permission.CAMERA"/>

4. Update the database, reset the demo data and start the server:

        cd ..\backend\SocietyConnect.Api
        dotnet ef migrations add AddVisitorPasses
        dotnet ef database drop --force
        dotnet run

5. In a second window run the checks FIRST, before using the app (about 195 checks):

        cd D:\SocietyConnect\SocietyConnect
        python tests\smoke_test.py

6. For the phone, reset the data again (`drop`, `dotnet run`), then:

        cd mobile
        flutter run -d <your device>

   The first build is slower because the scanner package downloads its model.
7. `git add .`, `git commit -m "Visitor passes"`, `git push`, then check that CI is green.
   (`pubspec.yaml` and `pubspec.lock` change, so they must be committed.)

## Try it on the phone
1. Log in as the resident 9000000001 / Demo@123. Tap the QR icon at the top, then **New pass**. Enter a guest name and create it.
2. The pass opens with a QR code and a 6-digit code.
3. On a second phone, or after logging out, log in as the guard 9000000003 and tap the scanner icon. Type the 6-digit code
   (or scan the QR from the other screen), check the details and tap **Check in**.
4. Back on the guard's visitor list the guest is "CheckedIn": tap **Check out** when they leave.
5. As the resident, open the pass again: a single-entry pass now says "Used up".
