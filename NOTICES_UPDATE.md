# Notices update

## Apply
1. Unzip over your project folder (replace files). New file: `mobile/lib/screens/notices_screen.dart`.
2. Create the database change, reset the demo data and start the server:

        cd backend\SocietyConnect.Api
        dotnet ef migrations add AddNotices
        dotnet ef database drop --force
        dotnet run

3. In a second window run the checks (about 75), then try the app:

        python D:\SocietyConnect\SocietyConnect\tests\smoke_test.py
        cd D:\SocietyConnect\SocietyConnect\mobile
        & "D:\Android\sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
        flutter run -d ZA222Z3P2P

4. `git add .`, `git commit -m "Notices"`, `git push`, then check that CI is green.

## Try it on the phone
- Log in as the admin (9000000004 / Demo@123), open the **Notices** tab, tap **New notice**, post one.
- Log in as the resident (9000000001) or guard (9000000003) and tap the megaphone icon at the top to read it.
- Back as the admin, delete it with the bin icon.
- Log in as 9000000005 (guard of the other society): the notice is not visible to them.
