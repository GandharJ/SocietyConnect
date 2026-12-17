namespace SocietyConnect.Api;

public static class Roles
{
    public const string Resident = "Resident";
    public const string Guard = "Guard";
    public const string Admin = "Admin";
}

public enum VisitStatus { Pending, Approved, Rejected, CheckedIn, CheckedOut }

public class Society
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
}

public class Flat
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public Society? Society { get; set; }
    public string Number { get; set; } = "";
}

public class User
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public Society? Society { get; set; }
    public string Name { get; set; } = "";
    public string Phone { get; set; } = "";
    public string Role { get; set; } = "";
    public int? FlatId { get; set; }
    public Flat? Flat { get; set; }
    public string PasswordHash { get; set; } = "";
}

public class Visit
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public int FlatId { get; set; }
    public Flat? Flat { get; set; }
    public string Name { get; set; } = "";
    public string Phone { get; set; } = "";
    public string Purpose { get; set; } = "";
    public VisitStatus Status { get; set; }
    public DateTimeOffset RequestedAt { get; set; }
    public DateTimeOffset? DecidedAt { get; set; }
    public DateTimeOffset? CheckedInAt { get; set; }
    public DateTimeOffset? CheckedOutAt { get; set; }
}

public record LoginRequest(string? Phone, string? Password);
public record NewVisit(int FlatId, string? Name, string? Phone, string? Purpose);

// What the app receives for each visitor.
public record VisitView(int Id, string Name, string Phone, string Purpose, VisitStatus Status,
    DateTimeOffset RequestedAt, DateTimeOffset? CheckedInAt, DateTimeOffset? CheckedOutAt, string Flat);
