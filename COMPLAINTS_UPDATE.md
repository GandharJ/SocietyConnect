# Complaints update

## Apply
1. Unzip over your project folder (replace files). New files: `format.dart` and three complaint screens.
2. Create the database change, reset the demo data and start the server:

        cd backend\SocietyConnect.Api
        dotnet ef migrations add AddComplaints
        dotnet ef database drop --force
        dotnet run

3. In a second window run the checks (about 105), then try the app:

        python D:\SocietyConnect\SocietyConnect\tests\smoke_test.py
        cd D:\SocietyConnect\SocietyConnect\mobile
        & "D:\Android\sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
        flutter run -d ZA222Z3P2P

4. `git add .`, `git commit -m "Complaints"`, `git push`, then check that CI is green.

## Try it on the phone
1. Log in as the resident 9000000001 / Demo@123. Tap the warning-triangle icon at the top, then **New complaint**:
   choose Lift, add a title and description, submit.
2. Open the complaint and write a comment.
3. Log in as the other resident 9000000002: the complaint is not visible.
4. Log in as the admin 9000000004: open the **Complaints** tab, open the complaint,
   change the status to In progress and add a reply.
5. Back as 9000000001, open the complaint: new status and the admin's reply are shown.
