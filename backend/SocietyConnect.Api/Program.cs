using System.Security.Claims;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Identity;
using SocietyConnect.Api;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddSingleton(new Store(
    builder.Configuration["DataFile"] ?? Path.Combine(builder.Environment.ContentRootPath, "data.json"),
    seedDemoData: builder.Environment.IsDevelopment()));

builder.Services.AddAuthentication(BearerTokenDefaults.AuthenticationScheme)
    .AddBearerToken(o => o.BearerTokenExpiration = TimeSpan.FromHours(12));
builder.Services.AddAuthorization();
builder.Services.ConfigureHttpJsonOptions(o =>
    o.SerializerOptions.Converters.Add(new JsonStringEnumConverter()));

// Slows down password guessing: 10 login attempts per minute from one address.
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy("login", ctx => RateLimitPartition.GetFixedWindowLimiter(
        ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(1) }));
});

var app = builder.Build();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

app.MapPost("/auth/login", (LoginRequest req, Store store) =>
{
    var user = store.Read(d => d.Users.FirstOrDefault(u => u.Phone == req.Phone));
    if (user is null || new PasswordHasher<string>()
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

// The signed-in user is always looked up on the server. The app never tells us
// which society or flat it belongs to, so one society cannot read another's data.
static User Me(ClaimsPrincipal p, Store store)
{
    var id = int.Parse(p.FindFirstValue(ClaimTypes.NameIdentifier)!);
    return store.Read(d => d.Users.Single(u => u.Id == id));
}

static object View(Visit v, Store.Data d) => new
{
    v.Id, v.Name, v.Phone, v.Purpose, v.Status, v.RequestedAt, v.CheckedInAt, v.CheckedOutAt,
    Flat = d.Flats.Single(f => f.Id == v.FlatId).Number
};

api.MapGet("/me", (ClaimsPrincipal p, Store store) =>
{
    var me = Me(p, store);
    return new { me.Name, me.Role };
});

api.MapGet("/flats", (ClaimsPrincipal p, Store store) =>
{
    var me = Me(p, store);
    return store.Read(d => d.Flats.Where(f => f.SocietyId == me.SocietyId)
        .Select(f => new { f.Id, f.Number }).ToList());
}).RequireAuthorization(r => r.RequireRole(Roles.Guard, Roles.Admin));

api.MapGet("/visitors", (ClaimsPrincipal p, Store store) =>
{
    var me = Me(p, store);
    return store.Read(d => d.Visits
        .Where(v => v.SocietyId == me.SocietyId && (me.Role != Roles.Resident || v.FlatId == me.FlatId))
        .OrderByDescending(v => v.Id)
        .Take(100)
        .Select(v => View(v, d))
        .ToList());
});

api.MapPost("/visitors", (NewVisit req, ClaimsPrincipal p, Store store) =>
{
    var me = Me(p, store);
    var name = req.Name?.Trim() ?? "";
    var phone = req.Phone?.Trim() ?? "";
    var purpose = req.Purpose?.Trim() ?? "";
    if (name.Length is 0 or > 80 || phone.Length > 15 || purpose.Length is 0 or > 120)
        return Results.BadRequest(new { error = "Enter a name (max 80), purpose (max 120) and phone (max 15)." });

    return store.Write(d =>
    {
        if (!d.Flats.Any(f => f.Id == req.FlatId && f.SocietyId == me.SocietyId))
            return Results.BadRequest(new { error = "Unknown flat." });

        var visit = new Visit
        {
            Id = d.Visits.Count + 1, SocietyId = me.SocietyId, FlatId = req.FlatId,
            Name = name, Phone = phone, Purpose = purpose,
            Status = VisitStatus.Pending, RequestedAt = DateTimeOffset.UtcNow
        };
        d.Visits.Add(visit);
        return Results.Created($"/visitors/{visit.Id}", View(visit, d));
    });
}).RequireAuthorization(r => r.RequireRole(Roles.Guard));

// Each action is allowed for one role and from one starting status only.
void MapAction(string action, string role, VisitStatus from, VisitStatus to) =>
    api.MapPost($"/visitors/{{id:int}}/{action}", (int id, ClaimsPrincipal p, Store store) =>
    {
        var me = Me(p, store);
        return store.Write(d =>
        {
            var v = d.Visits.FirstOrDefault(x => x.Id == id && x.SocietyId == me.SocietyId
                && (me.Role != Roles.Resident || x.FlatId == me.FlatId));
            if (v is null) return Results.NotFound();
            if (v.Status != from) return Results.Conflict(new { error = $"Visitor is already {v.Status}." });

            v.Status = to;
            var now = DateTimeOffset.UtcNow;
            if (to is VisitStatus.Approved or VisitStatus.Rejected) v.DecidedAt = now;
            if (to is VisitStatus.CheckedIn) v.CheckedInAt = now;
            if (to is VisitStatus.CheckedOut) v.CheckedOutAt = now;
            return Results.Ok(View(v, d));
        });
    }).RequireAuthorization(r => r.RequireRole(role));

MapAction("approve", Roles.Resident, VisitStatus.Pending, VisitStatus.Approved);
MapAction("reject", Roles.Resident, VisitStatus.Pending, VisitStatus.Rejected);
MapAction("checkin", Roles.Guard, VisitStatus.Approved, VisitStatus.CheckedIn);
MapAction("checkout", Roles.Guard, VisitStatus.CheckedIn, VisitStatus.CheckedOut);

app.Run();
