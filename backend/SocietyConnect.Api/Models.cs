namespace SocietyConnect.Api;

public static class Roles
{
    public const string Resident = "Resident";
    public const string Guard = "Guard";
    public const string Admin = "Admin";
}

public enum VisitStatus { Pending, Approved, Rejected, CheckedIn, CheckedOut }

public record User(int Id, int SocietyId, string Name, string Phone, string Role, int? FlatId, string PasswordHash);

public record Flat(int Id, int SocietyId, string Number);

public class Visit
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public int FlatId { get; set; }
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
