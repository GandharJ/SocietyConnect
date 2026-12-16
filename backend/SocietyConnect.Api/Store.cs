using System.Text.Json;
using Microsoft.AspNetCore.Identity;

namespace SocietyConnect.Api;

// Temporary storage: everything is kept in memory and saved to a JSON file.
// It will be replaced by PostgreSQL + Entity Framework Core in the next step.
public class Store
{
    public class Data
    {
        public List<User> Users { get; set; } = [];
        public List<Flat> Flats { get; set; } = [];
        public List<Visit> Visits { get; set; } = [];
    }

    private readonly string _path;
    private readonly Lock _lock = new();
    private readonly Data _data;

    public Store(string path, bool seedDemoData)
    {
        _path = path;
        if (File.Exists(path))
        {
            _data = JsonSerializer.Deserialize<Data>(File.ReadAllText(path))!;
        }
        else
        {
            _data = seedDemoData ? DemoData() : new Data();
            Save();
        }
    }

    public T Read<T>(Func<Data, T> query)
    {
        lock (_lock) return query(_data);
    }

    // Runs a change and saves it. The lock stops two requests changing data at once.
    public T Write<T>(Func<Data, T> change)
    {
        lock (_lock)
        {
            var result = change(_data);
            Save();
            return result;
        }
    }

    private void Save()
    {
        var temp = _path + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(_data));
        File.Move(temp, _path, overwrite: true);
    }

    // Sample accounts for development only.
    private static Data DemoData()
    {
        var hasher = new PasswordHasher<string>();
        User Make(int id, int society, string name, string phone, string role, int? flat) =>
            new(id, society, name, phone, role, flat, hasher.HashPassword(phone, "Demo@123"));

        return new Data
        {
            Flats = [new(1, 1, "A-101"), new(2, 1, "A-102"), new(3, 2, "B-201")],
            Users =
            [
                Make(1, 1, "Ravi (Resident A-101)", "9000000001", Roles.Resident, 1),
                Make(2, 1, "Meena (Resident A-102)", "9000000002", Roles.Resident, 2),
                Make(3, 1, "Suresh (Guard)", "9000000003", Roles.Guard, null),
                Make(4, 1, "Anita (Admin)", "9000000004", Roles.Admin, null),
                Make(5, 2, "Other society guard", "9000000005", Roles.Guard, null),
            ]
        };
    }
}
