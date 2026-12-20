namespace SocietyConnect.Api;

/// The money rules in one place.
public static class Billing
{
    // A one-time fine of 12% of the bill once it is more than 2 months past its due date.
    public const decimal FineRate = 0.12m;
    public const int FineAfterMonths = 2;

    // "Today" in India (UTC+5:30), so bills roll over at midnight local time.
    public static DateOnly Today() => DateOnly.FromDateTime(DateTime.UtcNow.AddHours(5.5));

    // Each bill is due on the last day of its month.
    public static DateOnly DueDate(int year, int month) => new(year, month, DateTime.DaysInMonth(year, month));

    public static decimal Fine(decimal amount, DateOnly dueDate, DateOnly asOf) =>
        asOf > dueDate.AddMonths(FineAfterMonths) ? Math.Round(amount * FineRate, 2) : 0m;

    public static BillView View(Bill b, string flat, DateOnly today)
    {
        // A paid bill keeps the fine that was charged when it was paid.
        var fine = b.PaidOn is null ? Fine(b.Amount, b.DueDate, today) : b.FineAmount;
        var status = b.PaidOn is not null ? "Paid" : today > b.DueDate ? "Overdue" : "Due";
        return new BillView(b.Id, b.Year, b.Month, flat, b.Amount, b.DueDate, fine, b.Amount + fine,
            status, b.PaidOn, b.Method);
    }
}
