using System.Security.Cryptography;

namespace SocietyConnect.Api;

/// Rules for visitor passes in one place.
public static class Passes
{
    public static string StatusOf(VisitorPass p, DateOnly today) =>
        p.Cancelled ? "Cancelled"
        : p.Uses >= p.MaxUses ? "Used up"
        : today > p.ValidTo ? "Expired"
        : today < p.ValidFrom ? "Not started"
        : "Valid";

    public static string Explain(string status) => status switch
    {
        "Cancelled" => "This pass was cancelled.",
        "Used up" => "This pass has already been used.",
        "Expired" => "This pass has expired.",
        "Not started" => "This pass is not valid yet.",
        _ => "This pass can no longer be used.",
    };

    public static PassView View(VisitorPass p, string flat, string resident, DateOnly today) =>
        new(p.Id, p.GuestName, p.Phone, p.Code, p.ValidFrom, p.ValidTo, p.MaxUses, p.Uses,
            StatusOf(p, today), flat, resident);

    // A random 6-digit code, for example 482913.
    public static string NewCode() => RandomNumberGenerator.GetInt32(100000, 1000000).ToString();

    public static bool IsCode([System.Diagnostics.CodeAnalysis.NotNullWhen(true)] string? code) => code is { Length: 6 } && code.All(char.IsAsciiDigit);
}
