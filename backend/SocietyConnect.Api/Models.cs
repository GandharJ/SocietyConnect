namespace SocietyConnect.Api;

public static class Roles
{
    public const string Resident = "Resident";
    public const string Guard = "Guard";
    public const string Admin = "Admin";
}

public enum ComplaintCategory { Water, Electricity, Lift, Cleaning, Security, Other }
public enum ComplaintStatus { Open, InProgress, Resolved }
public enum PaymentMethod { Cash, Upi, Cheque, Other }
public enum VisitStatus { Pending, Approved, Rejected, CheckedIn, CheckedOut }

public class Society
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    // Default monthly maintenance for each flat. 0 until the admin sets it.
    public decimal MaintenanceAmount { get; set; }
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

public class Bill
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public int FlatId { get; set; }
    public Flat? Flat { get; set; }
    public int Year { get; set; }
    public int Month { get; set; }
    public decimal Amount { get; set; }
    public DateOnly DueDate { get; set; }
    public DateOnly? PaidOn { get; set; }
    public PaymentMethod? Method { get; set; }
    // The fine that was charged when the bill was paid. Unpaid bills work it out live.
    public decimal FineAmount { get; set; }
}

public class VisitorPass
{
    public int Id { get; set; }
    public int SocietyId { get; set; }
    public int ResidentId { get; set; }
    public User? Resident { get; set; }
    public int FlatId { get; set; }
    public Flat? Flat { get; set; }
    public string GuestName { get; set; } = "";
    public string Phone { get; set; } = "";
    public string Code { get; set; } = "";
    public DateOnly ValidFrom { get; set; }
    public DateOnly ValidTo { get; set; }
    public int MaxUses { get; set; } = 1;
    public int Uses { get; set; }
    public bool Cancelled { get; set; }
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
public record NewPass(string? GuestName, string? Phone, DateOnly? ValidFrom, DateOnly? ValidTo, int? MaxUses);
public record RedeemPass(string? Code);
public record SetAmount(decimal? Amount);
public record GenerateBills(int Year, int Month);
public record PayBill(string? Method, DateOnly? PaidOn);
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
public record BillView(int Id, int Year, int Month, string Flat, decimal Amount, DateOnly DueDate,
    decimal Fine, decimal Total, string Status, DateOnly? PaidOn, PaymentMethod? Method);
public record PassView(int Id, string GuestName, string Phone, string Code, DateOnly ValidFrom, DateOnly ValidTo,
    int MaxUses, int Uses, string Status, string Flat, string Resident);
