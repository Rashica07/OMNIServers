namespace CraftPanel.Core;

/// <summary>
/// Minecraft's licence. Only the person at the computer can accept it, so everything that builds a server from Mojang's
/// files takes their answer as a value it can't do without (docs/design.md, section 9). <c>Eula.swift</c> in the Mac app is
/// the same.
/// </summary>
public static class Eula
{
    public const string Url = "https://www.minecraft.net/eula";

    /// <summary>The first line of everything that builds a server: before a folder is made or a byte is downloaded.</summary>
    public static void Check(bool accepted)
    {
        if (!accepted) throw new ProvisionException("Accept Minecraft's EULA first. Nothing was created.");
    }

    /// <summary>The only place that writes the yes. Other lines of an existing file stay as they are.</summary>
    public static void Write(string dir)
    {
        var file = Path.Combine(dir, "eula.txt");
        var old = File.Exists(file) ? File.ReadAllText(file) : "";
        File.WriteAllText(file, old.Length == 0 ? $"# Accepted in OMNIServers: {Url}\neula=true\n"
            : old.Contains("eula=") ? string.Join('\n', old.Split('\n').Select(l => l.StartsWith("eula=") ? "eula=true" : l))
            : old + "\neula=true\n");
    }
}
