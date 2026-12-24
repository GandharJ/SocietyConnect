# Fix: share the QR as a picture

Why the QR was missing: "Copy details" only copied text (name, code, dates). The new **Share QR and details**
button turns the QR card into a picture and opens the phone's share sheet (WhatsApp, Messages...).

## Apply
1. Unzip over your project (replaces `mobile/lib/screens/pass_detail_screen.dart`).
2. Add two packages:

        cd D:\SocietyConnect\SocietyConnect\mobile
        flutter pub add share_plus:^10.1.0 path_provider
        flutter pub get

3. Run the app again (`flutter run -d <device id>`). Open a pass, tap **Share QR and details**,
   choose WhatsApp: the guest receives a picture with the QR, the 6-digit code, flat and dates.
4. `git add .`, `git commit -m "Share QR as picture"`, `git push` (commit pubspec.yaml and pubspec.lock too).

## If you cannot add the packages
Take a screenshot of the pass screen and send that. The guest can also just say the 6-digit code to the guard.
