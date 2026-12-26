using System.Security.Claims;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using SocietyConnect.Api;

var builder = WebApplication.CreateBuilder(args);

// Login tokens are encrypted with keys. In a container those keys must live on a persistent
// volume (DataProtection__KeysPath), or every restart would log everybody out.
var keysPath = builder.Configuration["DataProtection:KeysPath"];
if (!string.IsNullOrEmpty(keysPath))
    builder.Services.AddDataProtection().PersistKeysToFileSystem(new DirectoryInfo(keysPath)).SetApplicationName("SocietyConnect");

// The database password is NOT stored in the code. See POSTGRES_SETUP.md.
var connection = builder.Configuration.GetConnectionString("Default")
    ?? throw new InvalidOperationException(
        "Missing database connection. Run the 'dotnet user-secrets set' command from POSTGRES_SETUP.md.");
builder.Services.AddDbContext<AppDb>(o => o.UseNpgsql(connection));

builder.Services.AddAuthentication(BearerTokenDefaults.AuthenticationScheme)
    .AddBearerToken(o => o.BearerTokenExpiration = TimeSpan.FromHours(12));
builder.Services.AddAuthorization();
builder.Services.ConfigureHttpJsonOptions(o =>
    o.SerializerOptions.Converters.Add(new JsonStringEnumConverter()));

// Slows down password guessing: 20 login attempts per minute from one address.
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy("login", ctx => RateLimitPartition.GetFixedWindowLimiter(
        ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 20, Window = TimeSpan.FromMinutes(1) }));
    // Slows down guessing of pass codes at the gate.
    o.AddPolicy("code", ctx => RateLimitPartition.GetFixedWindowLimiter(
        ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 60, Window = TimeSpan.FromMinutes(1) }));
});

var app = builder.Build();

// Startup tasks. Development: update the tables and add the demo accounts.
// Production: update the tables only when Database__MigrateOnStartup=true, and create
// the very first society and admin from the Bootstrap__* settings if the database is empty.
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDb>();
    if (app.Environment.IsDevelopment() || app.Configuration.GetValue<bool>("Database:MigrateOnStartup"))
        await db.Database.MigrateAsync();

    if (app.Environment.IsDevelopment())
        await AppDb.SeedDemoDataAsync(db);
    else
        await AppDb.BootstrapAsync(db, app.Configuration, app.Logger);
}

app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

// Used by Docker, load balancers and monitoring to see that the server and database are up.
app.MapGet("/health", async (AppDb db) =>
    await db.Database.CanConnectAsync() ? Results.Ok(new { status = "ok" }) : Results.StatusCode(503));

app.MapPost("/auth/login", async (LoginRequest req, AppDb db) =>
{
    var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Phone == req.Phone);
    if (user is null || !user.IsActive || new PasswordHasher<string>()
            .VerifyHashedPassword(user.Phone, user.PasswordHash, req.Password ?? "") == PasswordVerificationResult.Failed)
        return Results.Unauthorized();

    var identity = new ClaimsIdentity(
    [
        new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
        new Claim(ClaimTypes.Role, user.Role),
    ], BearerTokenDefaults.AuthenticationScheme);

    return Results.SignIn(new ClaimsPrincipal(identity), authenticationScheme: BearerTokenDefaults.AuthenticationScheme);
}).RequireRateLimiting("login");

var api = app.MapGroup("").RequireAuthorization();

// A deactivated user is locked out immediately, even if their login token is still valid.
api.AddEndpointFilter(async (ctx, next) =>
{
    var http = ctx.HttpContext;
    var db = http.RequestServices.GetRequiredService<AppDb>();
    var id = int.Parse(http.User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    var active = await db.Users.AsNoTracking().Where(u => u.Id == id).Select(u => (bool?)u.IsActive).SingleOrDefaultAsync();
    if (active != true) return Results.Unauthorized();
    return await next(ctx);
});

// The signed-in user is always looked up on the server. The app never tells us
// which society or flat it belongs to, so one society cannot read another's data.
static Task<User> Me(ClaimsPrincipal p, AppDb db)
{
    var id = int.Parse(p.FindFirstValue(ClaimTypes.NameIdentifier)!);
    return db.Users.AsNoTracking().SingleAsync(u => u.Id == id);
}

// Only the visits this user is allowed to see: own society, and for residents own flat.
static IQueryable<Visit> VisibleVisits(AppDb db, User me)
{
    var query = db.Visits.Where(v => v.SocietyId == me.SocietyId);
    return me.Role == Roles.Resident ? query.Where(v => v.FlatId == me.FlatId) : query;
}

static IQueryable<VisitView> Shape(IQueryable<Visit> visits) => visits.Select(v => new VisitView(
    v.Id, v.Name, v.Phone, v.Purpose, v.Status, v.RequestedAt, v.CheckedInAt, v.CheckedOutAt, v.Flat!.Number));

api.MapGet("/me", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return new { me.Name, me.Role, me.MustChangePassword };
});

api.MapPost("/me/password", async (ChangePassword req, ClaimsPrincipal p, AppDb db) =>
{
    var id = int.Parse(p.FindFirstValue(ClaimTypes.NameIdentifier)!);
    var user = await db.Users.SingleAsync(u => u.Id == id);
    var hasher = new PasswordHasher<string>();
    var current = req.CurrentPassword ?? "";
    var next = req.NewPassword ?? "";

    if (hasher.VerifyHashedPassword(user.Phone, user.PasswordHash, current) == PasswordVerificationResult.Failed)
        return Results.BadRequest(new { error = "Current password is wrong." });
    if (next.Length is < 8 or > 100)
        return Results.BadRequest(new { error = "New password must be 8 to 100 characters." });
    if (next == current)
        return Results.BadRequest(new { error = "Choose a different password." });

    user.PasswordHash = hasher.HashPassword(user.Phone, next);
    user.MustChangePassword = false;
    await db.SaveChangesAsync();
    return Results.NoContent();
});

api.MapGet("/flats", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await db.Flats.AsNoTracking()
        .Where(f => f.SocietyId == me.SocietyId)
        .OrderBy(f => f.Number)
        .Select(f => new { f.Id, f.Number })
        .ToListAsync();
}).RequireAuthorization(r => r.RequireRole(Roles.Guard, Roles.Admin));

api.MapGet("/visitors", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await Shape(VisibleVisits(db, me).AsNoTracking().OrderByDescending(v => v.Id).Take(100)).ToListAsync();
});

api.MapPost("/visitors", async (NewVisit req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var name = req.Name?.Trim() ?? "";
    var phone = req.Phone?.Trim() ?? "";
    var purpose = req.Purpose?.Trim() ?? "";
    if (name.Length is 0 or > 80 || phone.Length > 15 || purpose.Length is 0 or > 120)
        return Results.BadRequest(new { error = "Enter a name (max 80), purpose (max 120) and phone (max 15)." });

    if (!await db.Flats.AnyAsync(f => f.Id == req.FlatId && f.SocietyId == me.SocietyId))
        return Results.BadRequest(new { error = "Unknown flat." });

    var visit = new Visit
    {
        SocietyId = me.SocietyId, FlatId = req.FlatId,
        Name = name, Phone = phone, Purpose = purpose,
        Status = VisitStatus.Pending, RequestedAt = DateTimeOffset.UtcNow
    };
    db.Visits.Add(visit);
    await db.SaveChangesAsync();

    var created = await Shape(db.Visits.AsNoTracking().Where(v => v.Id == visit.Id)).SingleAsync();
    return Results.Created($"/visitors/{visit.Id}", created);
}).RequireAuthorization(r => r.RequireRole(Roles.Guard));

// Each action is allowed for one role and from one starting status only.
// The status check and the change happen in ONE database statement, so two
// people tapping at the same moment cannot both succeed.
void MapAction(string action, string role, VisitStatus from, VisitStatus to) =>
    api.MapPost($"/visitors/{{id:int}}/{action}", async (int id, ClaimsPrincipal p, AppDb db) =>
    {
        var me = await Me(p, db);
        var now = DateTimeOffset.UtcNow;
        var candidate = VisibleVisits(db, me).Where(v => v.Id == id && v.Status == from);

        var changed = to switch
        {
            VisitStatus.CheckedIn => await candidate.ExecuteUpdateAsync(s => s
                .SetProperty(v => v.Status, to).SetProperty(v => v.CheckedInAt, now)),
            VisitStatus.CheckedOut => await candidate.ExecuteUpdateAsync(s => s
                .SetProperty(v => v.Status, to).SetProperty(v => v.CheckedOutAt, now)),
            _ => await candidate.ExecuteUpdateAsync(s => s
                .SetProperty(v => v.Status, to).SetProperty(v => v.DecidedAt, now)),
        };

        if (changed == 0)
        {
            var current = await VisibleVisits(db, me).AsNoTracking()
                .Where(v => v.Id == id).Select(v => (VisitStatus?)v.Status).SingleOrDefaultAsync();
            return current is null
                ? Results.NotFound()
                : Results.Conflict(new { error = $"Visitor is already {current}." });
        }

        return Results.Ok(await Shape(db.Visits.AsNoTracking().Where(v => v.Id == id)).SingleAsync());
    }).RequireAuthorization(r => r.RequireRole(role));

MapAction("approve", Roles.Resident, VisitStatus.Pending, VisitStatus.Approved);
MapAction("reject", Roles.Resident, VisitStatus.Pending, VisitStatus.Rejected);
MapAction("checkin", Roles.Guard, VisitStatus.Approved, VisitStatus.CheckedIn);
MapAction("checkout", Roles.Guard, VisitStatus.CheckedIn, VisitStatus.CheckedOut);

// ---- Admin: flats and residents (always limited to the admin's own society) ----
var admin = api.MapGroup("/admin").RequireAuthorization(r => r.RequireRole(Roles.Admin));

admin.MapGet("/flats", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await db.Flats.AsNoTracking()
        .Where(f => f.SocietyId == me.SocietyId)
        .OrderBy(f => f.Number)
        .Select(f => new FlatView(f.Id, f.Number,
            db.Users.Count(u => u.FlatId == f.Id && u.Role == Roles.Resident && u.IsActive)))
        .ToListAsync();
});

admin.MapPost("/flats", async (NewFlat req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var number = req.Number?.Trim() ?? "";
    if (number.Length is 0 or > 20)
        return Results.BadRequest(new { error = "Enter a flat number (max 20 characters)." });

    var lower = number.ToLower();
    if (await db.Flats.AnyAsync(f => f.SocietyId == me.SocietyId && f.Number.ToLower() == lower))
        return Results.Conflict(new { error = "That flat already exists." });

    var flat = new Flat { SocietyId = me.SocietyId, Number = number };
    db.Flats.Add(flat);
    try { await db.SaveChangesAsync(); }
    catch (DbUpdateException) { return Results.Conflict(new { error = "That flat already exists." }); }

    return Results.Created($"/admin/flats/{flat.Id}", new FlatView(flat.Id, flat.Number, 0));
});

admin.MapGet("/residents", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await db.Users.AsNoTracking()
        .Where(u => u.SocietyId == me.SocietyId && u.Role == Roles.Resident)
        .OrderBy(u => u.Name)
        .Select(u => new ResidentView(u.Id, u.Name, u.Phone, u.Flat == null ? "" : u.Flat.Number, u.IsActive))
        .ToListAsync();
});

admin.MapPost("/residents", async (NewResident req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var name = req.Name?.Trim() ?? "";
    var phone = req.Phone?.Trim() ?? "";
    var password = req.Password ?? "";

    if (name.Length is 0 or > 80)
        return Results.BadRequest(new { error = "Enter the resident's name (max 80 characters)." });
    if (phone.Length != 10 || !phone.All(char.IsAsciiDigit))
        return Results.BadRequest(new { error = "Phone number must be exactly 10 digits." });
    if (password.Length is < 8 or > 100)
        return Results.BadRequest(new { error = "Temporary password must be 8 to 100 characters." });
    if (!await db.Flats.AnyAsync(f => f.Id == req.FlatId && f.SocietyId == me.SocietyId))
        return Results.BadRequest(new { error = "Unknown flat." });
    if (await db.Users.AnyAsync(u => u.Phone == phone))
        return Results.Conflict(new { error = "That phone number is already registered." });

    var user = new User
    {
        SocietyId = me.SocietyId, FlatId = req.FlatId, Name = name, Phone = phone,
        Role = Roles.Resident, MustChangePassword = true,
        PasswordHash = new PasswordHasher<string>().HashPassword(phone, password)
    };
    db.Users.Add(user);
    try { await db.SaveChangesAsync(); }
    catch (DbUpdateException) { return Results.Conflict(new { error = "That phone number is already registered." }); }

    var flatNumber = await db.Flats.AsNoTracking().Where(f => f.Id == req.FlatId).Select(f => f.Number).SingleAsync();
    return Results.Created($"/admin/residents/{user.Id}", new ResidentView(user.Id, user.Name, user.Phone, flatNumber, true));
});

// Only residents of the admin's own society can be switched on or off here.
void MapActive(string action, bool active) =>
    admin.MapPost($"/residents/{{id:int}}/{action}", async (int id, ClaimsPrincipal p, AppDb db) =>
    {
        var me = await Me(p, db);
        var changed = await db.Users
            .Where(u => u.Id == id && u.SocietyId == me.SocietyId && u.Role == Roles.Resident)
            .ExecuteUpdateAsync(s => s.SetProperty(u => u.IsActive, active));
        return changed == 0 ? Results.NotFound() : Results.NoContent();
    });

MapActive("deactivate", false);
MapActive("activate", true);

// ---- Notices: everyone in a society can read them, only the admin can post or delete ----
api.MapGet("/notices", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await db.Notices.AsNoTracking()
        .Where(n => n.SocietyId == me.SocietyId)
        .OrderByDescending(n => n.CreatedAt)
        .Take(50)
        .Select(n => new NoticeView(n.Id, n.Title, n.Body, n.CreatedAt))
        .ToListAsync();
});

admin.MapPost("/notices", async (NewNotice req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var title = req.Title?.Trim() ?? "";
    var body = req.Body?.Trim() ?? "";
    if (title.Length is 0 or > 100 || body.Length is 0 or > 1000)
        return Results.BadRequest(new { error = "Enter a title (max 100 characters) and a message (max 1000)." });

    var notice = new Notice { SocietyId = me.SocietyId, Title = title, Body = body, CreatedAt = DateTimeOffset.UtcNow };
    db.Notices.Add(notice);
    await db.SaveChangesAsync();
    return Results.Created($"/notices/{notice.Id}", new NoticeView(notice.Id, notice.Title, notice.Body, notice.CreatedAt));
});

admin.MapDelete("/notices/{id:int}", async (int id, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var deleted = await db.Notices.Where(n => n.Id == id && n.SocietyId == me.SocietyId).ExecuteDeleteAsync();
    return deleted == 0 ? Results.NotFound() : Results.NoContent();
});

// ---- Complaints: private to the resident who raised it and the admin of that society ----
static IQueryable<Complaint> VisibleComplaints(AppDb db, User me)
{
    var query = db.Complaints.Where(c => c.SocietyId == me.SocietyId);
    return me.Role == Roles.Admin ? query : query.Where(c => c.ResidentId == me.Id);
}

static IQueryable<ComplaintView> ShapeComplaints(AppDb db, IQueryable<Complaint> complaints) =>
    complaints.Select(c => new ComplaintView(c.Id, c.Category, c.Title, c.Description, c.Status,
        c.CreatedAt, c.UpdatedAt, c.Flat!.Number, c.Resident!.Name,
        db.ComplaintComments.Count(m => m.ComplaintId == c.Id)));

api.MapPost("/complaints", async (NewComplaint req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var title = req.Title?.Trim() ?? "";
    var description = req.Description?.Trim() ?? "";
    if (!Enum.TryParse<ComplaintCategory>(req.Category, true, out var category) || !Enum.IsDefined(category))
        return Results.BadRequest(new { error = "Choose a category." });
    if (title.Length is 0 or > 100 || description.Length is 0 or > 1000)
        return Results.BadRequest(new { error = "Enter a title (max 100 characters) and a description (max 1000)." });
    if (me.FlatId is null)
        return Results.BadRequest(new { error = "Your account has no flat." });

    var now = DateTimeOffset.UtcNow;
    var complaint = new Complaint
    {
        SocietyId = me.SocietyId, ResidentId = me.Id, FlatId = me.FlatId.Value,
        Category = category, Title = title, Description = description,
        Status = ComplaintStatus.Open, CreatedAt = now, UpdatedAt = now
    };
    db.Complaints.Add(complaint);
    await db.SaveChangesAsync();

    var created = await ShapeComplaints(db, db.Complaints.AsNoTracking().Where(c => c.Id == complaint.Id)).SingleAsync();
    return Results.Created($"/complaints/{complaint.Id}", created);
}).RequireAuthorization(r => r.RequireRole(Roles.Resident));

api.MapGet("/complaints", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    return await ShapeComplaints(db, VisibleComplaints(db, me).AsNoTracking()
        .OrderByDescending(c => c.CreatedAt).Take(100)).ToListAsync();
}).RequireAuthorization(r => r.RequireRole(Roles.Resident, Roles.Admin));

api.MapGet("/complaints/{id:int}", async (int id, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var complaint = await ShapeComplaints(db, VisibleComplaints(db, me).AsNoTracking().Where(c => c.Id == id))
        .SingleOrDefaultAsync();
    if (complaint is null) return Results.NotFound();

    var comments = await db.ComplaintComments.AsNoTracking()
        .Where(m => m.ComplaintId == id)
        .OrderBy(m => m.CreatedAt).ThenBy(m => m.Id)
        .Select(m => new CommentView(m.Id, m.User!.Name, m.User.Role, m.Text, m.CreatedAt))
        .ToListAsync();
    return Results.Ok(new ComplaintDetail(complaint, comments));
}).RequireAuthorization(r => r.RequireRole(Roles.Resident, Roles.Admin));

api.MapPost("/complaints/{id:int}/comments", async (int id, NewComment req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var text = req.Text?.Trim() ?? "";
    if (text.Length is 0 or > 500)
        return Results.BadRequest(new { error = "Enter a comment (max 500 characters)." });
    if (!await VisibleComplaints(db, me).AnyAsync(c => c.Id == id))
        return Results.NotFound();

    var comment = new ComplaintComment { ComplaintId = id, UserId = me.Id, Text = text, CreatedAt = DateTimeOffset.UtcNow };
    db.ComplaintComments.Add(comment);
    await db.SaveChangesAsync();
    return Results.Created($"/complaints/{id}", new CommentView(comment.Id, me.Name, me.Role, comment.Text, comment.CreatedAt));
}).RequireAuthorization(r => r.RequireRole(Roles.Resident, Roles.Admin));

admin.MapPost("/complaints/{id:int}/status", async (int id, SetStatus req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    if (!Enum.TryParse<ComplaintStatus>(req.Status, true, out var status) || !Enum.IsDefined(status))
        return Results.BadRequest(new { error = "Choose Open, InProgress or Resolved." });

    var now = DateTimeOffset.UtcNow;
    var changed = await db.Complaints
        .Where(c => c.Id == id && c.SocietyId == me.SocietyId)
        .ExecuteUpdateAsync(s => s.SetProperty(c => c.Status, status).SetProperty(c => c.UpdatedAt, now));
    return changed == 0 ? Results.NotFound() : Results.NoContent();
});

// ---- Maintenance bills ----
admin.MapGet("/billing/settings", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var amount = await db.Societies.AsNoTracking().Where(s => s.Id == me.SocietyId).Select(s => s.MaintenanceAmount).SingleAsync();
    return new { amount, fineRatePercent = Billing.FineRate * 100, fineAfterMonths = Billing.FineAfterMonths };
});

admin.MapPut("/billing/settings", async (SetAmount req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    if (req.Amount is not > 0 or > 1_000_000)
        return Results.BadRequest(new { error = "Enter an amount above 0 and up to 1,000,000." });
    var amount = Math.Round(req.Amount.Value, 2);
    await db.Societies.Where(s => s.Id == me.SocietyId).ExecuteUpdateAsync(s => s.SetProperty(x => x.MaintenanceAmount, amount));
    return Results.NoContent();
});

// Creates the month's bill for every flat that does not have one yet. Safe to repeat.
admin.MapPost("/bills/generate", async (GenerateBills req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    if (req.Year is < 2020 or > 2100 || req.Month is < 1 or > 12)
        return Results.BadRequest(new { error = "Choose a valid month." });
    if (new DateOnly(req.Year, req.Month, 1) > new DateOnly(today.Year, today.Month, 1).AddMonths(1))
        return Results.BadRequest(new { error = "You can only create bills up to next month." });

    var amount = await db.Societies.AsNoTracking().Where(s => s.Id == me.SocietyId).Select(s => s.MaintenanceAmount).SingleAsync();
    if (amount <= 0)
        return Results.BadRequest(new { error = "Set the monthly amount first." });

    var flatIds = await db.Flats.Where(f => f.SocietyId == me.SocietyId).Select(f => f.Id).ToListAsync();
    var have = await db.Bills.Where(b => b.SocietyId == me.SocietyId && b.Year == req.Year && b.Month == req.Month)
        .Select(b => b.FlatId).ToListAsync();
    var missing = flatIds.Except(have).ToList();

    var due = Billing.DueDate(req.Year, req.Month);
    foreach (var flatId in missing)
        db.Bills.Add(new Bill { SocietyId = me.SocietyId, FlatId = flatId, Year = req.Year, Month = req.Month, Amount = amount, DueDate = due });
    try { await db.SaveChangesAsync(); }
    catch (DbUpdateException) { return Results.Conflict(new { error = "Bills were created at the same time. Try again." }); }

    return Results.Ok(new { created = missing.Count, skipped = have.Count });
});

admin.MapGet("/bills", async (int? year, int? month, bool? unpaid, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    var query = db.Bills.AsNoTracking().Where(b => b.SocietyId == me.SocietyId);
    if (year is not null) query = query.Where(b => b.Year == year);
    if (month is not null) query = query.Where(b => b.Month == month);
    if (unpaid == true) query = query.Where(b => b.PaidOn == null);

    var rows = await query
        .OrderByDescending(b => b.Year).ThenByDescending(b => b.Month).ThenBy(b => b.Flat!.Number)
        .Take(500)
        .Select(b => new { Bill = b, Flat = b.Flat!.Number })
        .ToListAsync();
    return rows.Select(r => Billing.View(r.Bill, r.Flat, today)).ToList();
});

admin.MapPost("/bills/{id:int}/pay", async (int id, PayBill req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    if (!Enum.TryParse<PaymentMethod>(req.Method, true, out var method) || !Enum.IsDefined(method))
        return Results.BadRequest(new { error = "Choose Cash, Upi, Cheque or Other." });
    var paidOn = req.PaidOn ?? today;
    if (paidOn > today)
        return Results.BadRequest(new { error = "The payment date cannot be in the future." });

    var bill = await db.Bills.AsNoTracking().FirstOrDefaultAsync(b => b.Id == id && b.SocietyId == me.SocietyId);
    if (bill is null) return Results.NotFound();
    if (bill.PaidOn is not null) return Results.Conflict(new { error = "This bill is already paid." });
    if (paidOn < new DateOnly(bill.Year, bill.Month, 1))
        return Results.BadRequest(new { error = "The payment date is before the bill month." });

    var fine = Billing.Fine(bill.Amount, bill.DueDate, paidOn);
    var amount = bill.Amount;
    // Only succeeds if the bill is still unpaid and its amount did not change meanwhile.
    var changed = await db.Bills.Where(b => b.Id == id && b.PaidOn == null && b.Amount == amount)
        .ExecuteUpdateAsync(s => s
            .SetProperty(b => b.PaidOn, (DateOnly?)paidOn)
            .SetProperty(b => b.Method, (PaymentMethod?)method)
            .SetProperty(b => b.FineAmount, fine));
    if (changed == 0) return Results.Conflict(new { error = "The bill changed. Refresh and try again." });

    var row = await db.Bills.AsNoTracking().Where(b => b.Id == id).Select(b => new { Bill = b, Flat = b.Flat!.Number }).SingleAsync();
    return Results.Ok(Billing.View(row.Bill, row.Flat, today));
});

// Change the amount of one unpaid bill (for example a smaller flat).
admin.MapPost("/bills/{id:int}/amount", async (int id, SetAmount req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    if (req.Amount is not > 0 or > 1_000_000)
        return Results.BadRequest(new { error = "Enter an amount above 0 and up to 1,000,000." });
    var amount = Math.Round(req.Amount.Value, 2);

    var changed = await db.Bills.Where(b => b.Id == id && b.SocietyId == me.SocietyId && b.PaidOn == null)
        .ExecuteUpdateAsync(s => s.SetProperty(b => b.Amount, amount));
    if (changed > 0) return Results.NoContent();

    return await db.Bills.AnyAsync(b => b.Id == id && b.SocietyId == me.SocietyId)
        ? Results.Conflict(new { error = "A paid bill cannot be changed." })
        : Results.NotFound();
});

// A resident sees only the bills of their own flat.
api.MapGet("/bills", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    var rows = await db.Bills.AsNoTracking()
        .Where(b => b.SocietyId == me.SocietyId && b.FlatId == me.FlatId)
        .OrderByDescending(b => b.Year).ThenByDescending(b => b.Month)
        .Take(36)
        .Select(b => new { Bill = b, Flat = b.Flat!.Number })
        .ToListAsync();
    return rows.Select(r => Billing.View(r.Bill, r.Flat, today)).ToList();
}).RequireAuthorization(r => r.RequireRole(Roles.Resident));

// ---- Visitor passes: a resident pre-approves a guest, the guard checks the code at the gate ----
api.MapPost("/passes", async (NewPass req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    var name = req.GuestName?.Trim() ?? "";
    var phone = req.Phone?.Trim() ?? "";
    var from = req.ValidFrom ?? today;
    var to = req.ValidTo ?? from;
    var uses = req.MaxUses ?? 1;

    if (name.Length is 0 or > 80 || phone.Length > 15)
        return Results.BadRequest(new { error = "Enter the guest's name (max 80) and phone (max 15)." });
    if (from < today)
        return Results.BadRequest(new { error = "The start date cannot be in the past." });
    if (to < from)
        return Results.BadRequest(new { error = "The end date cannot be before the start date." });
    if (to.DayNumber - from.DayNumber > 30)
        return Results.BadRequest(new { error = "A pass can last at most 31 days." });
    if (uses is < 1 or > 20)
        return Results.BadRequest(new { error = "Uses must be between 1 and 20." });
    if (me.FlatId is null)
        return Results.BadRequest(new { error = "Your account has no flat." });

    VisitorPass? pass = null;
    for (var attempt = 0; attempt < 10 && pass is null; attempt++)
    {
        var candidate = new VisitorPass
        {
            SocietyId = me.SocietyId, ResidentId = me.Id, FlatId = me.FlatId.Value,
            GuestName = name, Phone = phone, Code = Passes.NewCode(),
            ValidFrom = from, ValidTo = to, MaxUses = uses, CreatedAt = DateTimeOffset.UtcNow
        };
        if (await db.Passes.AnyAsync(x => x.SocietyId == me.SocietyId && x.Code == candidate.Code)) continue;
        db.Passes.Add(candidate);
        try { await db.SaveChangesAsync(); pass = candidate; }
        catch (DbUpdateException) { db.Entry(candidate).State = EntityState.Detached; }
    }
    if (pass is null)
        return Results.Conflict(new { error = "Could not create a code. Please try again." });

    var flat = await db.Flats.AsNoTracking().Where(f => f.Id == pass.FlatId).Select(f => f.Number).SingleAsync();
    return Results.Created($"/passes/{pass.Id}", Passes.View(pass, flat, me.Name, today));
}).RequireAuthorization(r => r.RequireRole(Roles.Resident));

api.MapGet("/passes", async (ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    var rows = await db.Passes.AsNoTracking()
        .Where(x => x.ResidentId == me.Id)
        .OrderByDescending(x => x.CreatedAt)
        .Take(50)
        .Select(x => new { Pass = x, Flat = x.Flat!.Number, Resident = x.Resident!.Name })
        .ToListAsync();
    return rows.Select(r => Passes.View(r.Pass, r.Flat, r.Resident, today)).ToList();
}).RequireAuthorization(r => r.RequireRole(Roles.Resident));

// Cancelling twice is fine. Only the resident who made the pass can cancel it.
api.MapPost("/passes/{id:int}/cancel", async (int id, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var changed = await db.Passes.Where(x => x.Id == id && x.ResidentId == me.Id)
        .ExecuteUpdateAsync(s => s.SetProperty(x => x.Cancelled, true));
    return changed == 0 ? Results.NotFound() : Results.NoContent();
}).RequireAuthorization(r => r.RequireRole(Roles.Resident));

// The guard looks a code up first, to see who it is for and whether it is still valid.
api.MapGet("/passes/lookup/{code}", async (string code, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    if (!Passes.IsCode(code))
        return Results.BadRequest(new { error = "A code has 6 digits." });

    var row = await db.Passes.AsNoTracking()
        .Where(x => x.SocietyId == me.SocietyId && x.Code == code)
        .Select(x => new { Pass = x, Flat = x.Flat!.Number, Resident = x.Resident!.Name })
        .FirstOrDefaultAsync();
    return row is null
        ? Results.NotFound(new { error = "No pass with that code." })
        : Results.Ok(Passes.View(row.Pass, row.Flat, row.Resident, Billing.Today()));
}).RequireAuthorization(r => r.RequireRole(Roles.Guard)).RequireRateLimiting("code");

// Checks the guest in. The use is counted and the visit recorded together, or not at all.
api.MapPost("/passes/redeem", async (RedeemPass req, ClaimsPrincipal p, AppDb db) =>
{
    var me = await Me(p, db);
    var today = Billing.Today();
    var code = req.Code?.Trim();
    if (!Passes.IsCode(code))
        return Results.BadRequest(new { error = "A code has 6 digits." });

    var pass = await db.Passes.AsNoTracking().FirstOrDefaultAsync(x => x.SocietyId == me.SocietyId && x.Code == code);
    if (pass is null) return Results.NotFound(new { error = "No pass with that code." });

    var status = Passes.StatusOf(pass, today);
    if (status != "Valid") return Results.Conflict(new { error = Passes.Explain(status) });

    await using var tx = await db.Database.BeginTransactionAsync();
    var changed = await db.Passes
        .Where(x => x.Id == pass.Id && !x.Cancelled && x.Uses < x.MaxUses && x.ValidFrom <= today && x.ValidTo >= today)
        .ExecuteUpdateAsync(s => s.SetProperty(x => x.Uses, x => x.Uses + 1));
    if (changed == 0) return Results.Conflict(new { error = Passes.Explain("") });

    var now = DateTimeOffset.UtcNow;
    var visit = new Visit
    {
        SocietyId = pass.SocietyId, FlatId = pass.FlatId, Name = pass.GuestName, Phone = pass.Phone,
        Purpose = "Pre-approved pass", Status = VisitStatus.CheckedIn,
        RequestedAt = now, DecidedAt = now, CheckedInAt = now
    };
    db.Visits.Add(visit);
    await db.SaveChangesAsync();
    await tx.CommitAsync();

    var created = await Shape(db.Visits.AsNoTracking().Where(v => v.Id == visit.Id)).SingleAsync();
    return Results.Created($"/visitors/{visit.Id}", created);
}).RequireAuthorization(r => r.RequireRole(Roles.Guard)).RequireRateLimiting("code");

app.Run();
