using System.IO;
using System.Text.Json;

namespace DesktopPet;

public sealed class ActionSpec
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Role { get; set; } = "custom";
    public double FrameDuration { get; set; } = 0.14;
    public bool Loops { get; set; } = true;
    public bool ShowInMenu { get; set; } = true;
}

public sealed class WindowSpec
{
    public double Width { get; set; } = 280;
    public double Height { get; set; } = 520;
}

public sealed class PetConfig
{
    public string DisplayName { get; set; } = "Desktop Pet";
    public string MenuIcon { get; set; } = "✨";
    public string CharacterFile { get; set; } = "character.png";
    public string StartupPhrase { get; set; } = "Hello!";
    public List<string> Phrases { get; set; } = [];
    public WindowSpec Window { get; set; } = new();
    public string DefaultSize { get; set; } = "normal";
    public string DefaultMischiefLevel { get; set; } = "playful";
    public List<string> EnabledScripts { get; set; } = [];
    public List<ActionSpec> Actions { get; set; } = [];

    public ActionSpec? ActionForRole(string role) =>
        Actions.FirstOrDefault(action => action.Role == role)
        ?? Actions.FirstOrDefault(action => action.Role == "idle");

    public static PetConfig Load()
    {
        var path = Path.Combine(
            AppContext.BaseDirectory,
            "Resources",
            "pet-config.json"
        );
        var options = new JsonSerializerOptions
        {
            PropertyNameCaseInsensitive = true
        };
        var config = JsonSerializer.Deserialize<PetConfig>(
            File.ReadAllText(path),
            options
        );
        return config ?? throw new InvalidDataException(
            "Resources/pet-config.json is invalid."
        );
    }
}
