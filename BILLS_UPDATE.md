# Maintenance bills update

## The late fine rule
- Each bill is due on the last day of its month.
- If a bill is still unpaid more than 2 months after that date, a one-time fine of 12% of that bill is added.
  Example: a Rs 2,500 bill for December 2026 (due 31 Dec) gets a Rs 300 fine from 1 March 2027.
- Every late bill gets its own fine, once. No compounding.
- If an admin marks a bill paid, the fine is worked out from the payment date and then stays on the bill.
  An admin can enter an earlier payment date (for example cash received last week).
- The numbers live in `backend/SocietyConnect.Api/Billing.cs` (FineRate, FineAfterMonths) if the committee changes the rule.
- Please check the rule against your society's bye-laws before using it for real.

## Apply
1. Unzip over your project folder (replace files). New files: `Billing.cs`, `format.dart` changes,
   `bills_screen.dart`, `admin_bills_view.dart`.
2. Create the database change, reset the demo data and start the server:

        cd backend\SocietyConnect.Api
        dotnet ef migrations add AddBills
        dotnet ef database drop --force
        dotnet run

3. In a second window run the checks (about 150), then try the app:

        python D:\SocietyConnect\SocietyConnect\tests\smoke_test.py
        cd D:\SocietyConnect\SocietyConnect\mobile
        & "D:\Android\sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
        flutter run -d ZA222Z3P2P

4. `git add .`, `git commit -m "Maintenance bills"`, `git push`, then check that CI is green.

## Try it on the phone
1. Log in as the admin 9000000004 / Demo@123 and open the **Bills** tab. The monthly amount shows Rs 2,500.
2. Use the arrows to go back 4 months, tap **Create bills for this month**. Each flat gets a bill with a Rs 300 fine
   (it is more than 2 months late). Go back 1 month and create those too: no fine yet.
3. Tap the menu on a bill: **Mark as paid** (choose Cash/UPI, optionally a different date) or **Change amount**.
4. Log in as the resident 9000000001: tap the receipt icon at the top to see the bills, the fine and the total to pay.
5. Log in as 9000000002: different flat, different bills.
