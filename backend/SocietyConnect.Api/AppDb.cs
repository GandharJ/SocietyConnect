using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace SocietyConnect.Api;

public class AppDb(DbContextOptions<AppDb> options) : DbContext(options)
{
    public DbSet<Society> Societies => Set<Society>();
    public DbSet<Flat> Flats => Set<Flat>();
    public DbSet<User> Users => Set<User>();
    public DbSet<Visit> Visits => Set<Visit>();
    public DbSet<Notice> Notices => Set<Notice>();
    public DbSet<Bill> Bills => Set<Bill>();
    public DbSet<VisitorPass> Passes => Set<VisitorPass>();
    public DbSet<Complaint> Complaints => Set<Complaint>();
    public DbSet<ComplaintComment> ComplaintComments => Set<ComplaintComment>();

    protected override void OnModelCreating(ModelBuilder b)
    {
        b.Entity<Flat>().HasIndex(f => new { f.SocietyId, f.Number }).IsUnique();
        b.Entity<User>().HasIndex(u => u.Phone).IsUnique();

        b.Entity<Visit>().Property(v => v.Status).HasConversion<string>().HasMaxLength(20);
        b.Entity<Visit>().HasIndex(v => new { v.SocietyId, v.FlatId });
        // A visit can never point at a flat of another society.
        b.Entity<Visit>().HasOne<Society>().WithMany().HasForeignKey(v => v.SocietyId);
        b.Entity<Visit>().HasOne(v => v.Flat).WithMany().HasForeignKey(v => v.FlatId);

        b.Entity<Notice>().HasIndex(n => new { n.SocietyId, n.CreatedAt });

        // A code identifies one pass within a society.
        b.Entity<VisitorPass>().HasIndex(x => new { x.SocietyId, x.Code }).IsUnique();
        b.Entity<VisitorPass>().HasIndex(x => x.ResidentId);
        b.Entity<VisitorPass>().HasOne<Society>().WithMany().HasForeignKey(x => x.SocietyId);
        b.Entity<VisitorPass>().HasOne(x => x.Resident).WithMany().HasForeignKey(x => x.ResidentId);
        b.Entity<VisitorPass>().HasOne(x => x.Flat).WithMany().HasForeignKey(x => x.FlatId);

        b.Entity<Society>().Property(s => s.MaintenanceAmount).HasPrecision(10, 2);
        b.Entity<Bill>().Property(x => x.Amount).HasPrecision(10, 2);
        b.Entity<Bill>().Property(x => x.FineAmount).HasPrecision(10, 2);
        b.Entity<Bill>().Property(x => x.Method).HasConversion<string>().HasMaxLength(20);
        // One bill per flat per month.
        b.Entity<Bill>().HasIndex(x => new { x.FlatId, x.Year, x.Month }).IsUnique();
        b.Entity<Bill>().HasIndex(x => new { x.SocietyId, x.Year, x.Month });
        b.Entity<Bill>().HasOne<Society>().WithMany().HasForeignKey(x => x.SocietyId);
        b.Entity<Bill>().HasOne(x => x.Flat).WithMany().HasForeignKey(x => x.FlatId);

        b.Entity<Complaint>().Property(c => c.Category).HasConversion<string>().HasMaxLength(20);
        b.Entity<Complaint>().Property(c => c.Status).HasConversion<string>().HasMaxLength(20);
        b.Entity<Complaint>().HasIndex(c => new { c.SocietyId, c.CreatedAt });
        b.Entity<Complaint>().HasIndex(c => c.ResidentId);
        b.Entity<Complaint>().HasOne<Society>().WithMany().HasForeignKey(c => c.SocietyId);
        b.Entity<Complaint>().HasOne(c => c.Resident).WithMany().HasForeignKey(c => c.ResidentId);
        b.Entity<Complaint>().HasOne(c => c.Flat).WithMany().HasForeignKey(c => c.FlatId);
        b.Entity<ComplaintComment>().HasIndex(m => m.ComplaintId);
        b.Entity<ComplaintComment>().HasOne<Complaint>().WithMany().HasForeignKey(m => m.ComplaintId);
        b.Entity<ComplaintComment>().HasOne(m => m.User).WithMany().HasForeignKey(m => m.UserId);

        b.Entity<User>().HasOne(u => u.Flat).WithMany().HasForeignKey(u => u.FlatId);
    }

    // Sample accounts for development only. Runs once, when the database is empty.
    public static async Task SeedDemoDataAsync(AppDb db)
    {
        if (await db.Societies.AnyAsync()) return;

        var hasher = new PasswordHasher<string>();
        var s1 = new Society { Name = "Green Park Society", MaintenanceAmount = 2500m };
        var s2 = new Society { Name = "Other Society", MaintenanceAmount = 2000m };
        var a101 = new Flat { Society = s1, Number = "A-101" };
        var a102 = new Flat { Society = s1, Number = "A-102" };
        var b201 = new Flat { Society = s2, Number = "B-201" };
        db.Flats.AddRange(a101, a102, b201);

        User Make(Society s, string name, string phone, string role, Flat? flat) => new()
        {
            Society = s, Name = name, Phone = phone, Role = role, Flat = flat,
            PasswordHash = hasher.HashPassword(phone, "Demo@123")
        };

        db.Users.AddRange(
            Make(s1, "Ravi (Resident A-101)", "9000000001", Roles.Resident, a101),
            Make(s1, "Meena (Resident A-102)", "9000000002", Roles.Resident, a102),
            Make(s1, "Suresh (Guard)", "9000000003", Roles.Guard, null),
            Make(s1, "Anita (Admin)", "9000000004", Roles.Admin, null),
            Make(s2, "Other society guard", "9000000005", Roles.Guard, null),
            Make(s2, "Other society admin", "9000000006", Roles.Admin, null));

        db.Notices.Add(new Notice
        {
            Society = s1, Title = "Welcome to SocietyConnect",
            Body = "Notices from the committee will appear here.", CreatedAt = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
    }

    // Production first start: creates the first society and its admin from settings, once.
    public static async Task BootstrapAsync(AppDb db, IConfiguration config, ILogger logger)
    {
        if (await db.Societies.AnyAsync()) return;

        var society = config["Bootstrap:SocietyName"]?.Trim();
        var name = config["Bootstrap:AdminName"]?.Trim();
        var phone = config["Bootstrap:AdminPhone"]?.Trim();
        var password = config["Bootstrap:AdminPassword"];

        if (string.IsNullOrEmpty(society) || string.IsNullOrEmpty(name) ||
            string.IsNullOrEmpty(phone) || string.IsNullOrEmpty(password))
        {
            logger.LogWarning("The database has no society yet. Set the Bootstrap__SocietyName, Bootstrap__AdminName, " +
                              "Bootstrap__AdminPhone and Bootstrap__AdminPassword settings to create the first admin.");
            return;
        }
        if (phone.Length != 10 || !phone.All(char.IsAsciiDigit) || password.Length < 8)
            throw new InvalidOperationException("Bootstrap settings are invalid: the phone must be 10 digits and the password at least 8 characters.");

        db.Users.Add(new User
        {
            Society = new Society { Name = society },
            Name = name, Phone = phone, Role = Roles.Admin, MustChangePassword = true,
            PasswordHash = new PasswordHasher<string>().HashPassword(phone, password)
        });
        await db.SaveChangesAsync();
        logger.LogInformation("Created the first society '{Society}' and its admin. The admin must change the password at first login.", society);
    }
}
