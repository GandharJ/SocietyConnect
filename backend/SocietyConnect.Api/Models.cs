namespace SocietyConnect.Api;

public static class Roles
{
    public const string Resident = "Resident";
    public const string Guard = "Guard";
    public const string Admin = "Admin";
}

public enum ComplaintCategory { Water, Electricity, Lift, Cleaning, Security, Other }
public enum ComplaintStatus { Open, InProgress, Resolved }
public enum VisitStatus { Pending, Approved, Rejected, CheckedIn, CheckedOut }

public class Society
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
}

public class Notice
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public Society? Society { get; set; }
    public string Title { get; set; } = "";
    public string Body { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}

public class Complaint
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public int ResidentId { get; set; }
    public User? Resident { get; set; }
    public int FlatId { get; set; }
    public Flat? Flat { get; set; }
    public ComplaintCategory Category { get; set; }
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public ComplaintStatus Status { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

public class ComplaintComment
{
    public int Id { get; set; }
    public int ComplaintId { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    public string Text { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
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
    // A deactivated user (for example a resident who moved out) can no longer log in.
    public bool IsActive { get; set; } = true;
    // True for accounts created by an admin with a temporary password.
    public bool MustChangePassword { get; set; }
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
public record NewComplaint(string? Category, string? Title, string? Description);
public record NewComment(string? Text);
public record SetStatus(string? Status);
public record NewNotice(string? Title, string? Body);
public record NewFlat(string? Number);
public record NewResident(string? Name, string? Phone, int FlatId, string? Password);
public record ChangePassword(string? CurrentPassword, string? NewPassword);
public record NewVisit(int FlatId, string? Name, string? Phone, string? Purpose);

// What the app receives for each visitor.
public record VisitView(int Id, string Name, string Phone, string Purpose, VisitStatus Status,
    DateTimeOffset RequestedAt, DateTimeOffset? CheckedInAt, DateTimeOffset? CheckedOutAt, string Flat);

public record FlatView(int Id, string Number, int Residents);
public record ResidentView(int Id, string Name, string Phone, string Flat, bool IsActive);
public record NoticeView(int Id, string Title, string Body, DateTimeOffset CreatedAt);
public record ComplaintView(int Id, ComplaintCategory Category, string Title, string Description,
    ComplaintStatus Status, DateTimeOffset CreatedAt, DateTimeOffset UpdatedAt, string Flat, string Resident, int Comments);
public record CommentView(int Id, string Author, string Role, string Text, DateTimeOffset CreatedAt);
public record ComplaintDetail(ComplaintView Complaint, List<CommentView> Comments);
