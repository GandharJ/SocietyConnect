# Moving SocietyConnect to PostgreSQL (installed on D:)

## 1. Install PostgreSQL
1. Download the Windows installer from https://www.postgresql.org/download/windows/ (EDB installer, version 17 or newer).
2. In the installer:
   - **Installation Directory:** `D:\PostgreSQL\17`
   - **Data Directory:** `D:\PostgreSQL\17\data`
   - Components: PostgreSQL Server and Command Line Tools (pgAdmin is optional; it is large).
   - **Password** for the `postgres` user: choose one and write it down. Keep port `5432`.
3. Skip "Stack Builder" at the end.

## 2. Create the database
    & "D:\PostgreSQL\17\bin\psql.exe" -U postgres -c "CREATE DATABASE societyconnect;"

(Enter the password when asked. If your folder is not `17`, change the path.)

## 3. Give the app the password (kept out of git)
    cd D:\SocietyConnect\SocietyConnect\backend\SocietyConnect.Api
    dotnet user-secrets init
    dotnet user-secrets set "ConnectionStrings:Default" "Host=localhost;Port=5432;Database=societyconnect;Username=postgres;Password=YOUR_PASSWORD"

## 4. Create the tables (first time only)
    dotnet tool install --global dotnet-ef --version "10.*"
    dotnet restore
    dotnet ef migrations add InitialCreate

This creates a `Migrations` folder. Commit it to git.

## 5. Run
    dotnet run

On the first start the app creates the tables and adds the demo accounts.
Everything else (phone app, `adb reverse`, logins) works exactly as before.

## Reset the database (for a clean test run)
    dotnet ef database drop --force
    dotnet run
    python ..\..\tests\smoke_test.py

## Backups
    & "D:\PostgreSQL\17\bin\pg_dump.exe" -U postgres -F c -f D:\Backups\societyconnect.dump societyconnect

You can delete `data.json` now; it is no longer used.
