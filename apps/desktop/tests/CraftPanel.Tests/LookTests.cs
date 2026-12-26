using System.Runtime.CompilerServices;
using System.Text.Json;
using System.Text.RegularExpressions;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Runtime;
using SkiaSharp;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>The design system: one list of colours shared with the Mac app, readable everywhere, and glass that can be turned off.</summary>
public class LookTests
{
    static string Repo([CallerFilePath] string here = "") => Path.GetFullPath(Path.Combine(Path.GetDirectoryName(here)!, "..", "..", "..", ".."));
    static string AppDir => Path.Combine(Repo(), "apps", "desktop", "src", "CraftPanel.App");
    static Application App => Application.Current!;

    static IEnumerable<(string File, string Text)> Sources(params string[] endings) =>
        Directory.EnumerateFiles(AppDir, "*", SearchOption.AllDirectories)
            .Where(f => endings.Any(f.EndsWith) && !f.Contains("/obj/") && !f.Contains("/bin/") && !f.Contains("\\obj\\") && !f.Contains("\\bin\\"))
            .Select(f => (Path.GetRelativePath(AppDir, f), File.ReadAllText(f)));

    // ---- the same values as the Mac ----------------------------------------------------------------

    static Token Parse(JsonElement e)
    {
        var s = e.GetString()!.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return new(Convert.ToUInt32(s[0].TrimStart('#'), 16), s.Length > 1 ? (double)(decimal.Parse(s[1].TrimEnd('%'), System.Globalization.CultureInfo.InvariantCulture) / 100) : 1);
    }

    [Fact]
    public void EveryColourMatchesTheSharedFile()
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(Repo(), "docs", "design-tokens.json")));
        var root = doc.RootElement;
        var seen = 0;
        foreach (var (theme, palette) in new[] { ("dark", Palette.Dark), ("light", Palette.Light) })
        {
            var ours = palette.All().ToDictionary(t => t.Name, t => t.Token, StringComparer.OrdinalIgnoreCase);
            foreach (var t in root.GetProperty("themes").GetProperty(theme).EnumerateObject().Concat(root.GetProperty("fixed").EnumerateObject()).Where(t => t.Name != "_about"))
            {
                Assert.True(ours.TryGetValue(t.Name, out var mine), $"{t.Name} is missing here");
                Assert.Equal(Parse(t.Value), mine);
                seen++;
            }
        }
        Assert.True(seen > 60, $"only {seen} colours were compared");
        Assert.Equal(root.GetProperty("accents").EnumerateObject().Select(a => a.Name).Where(n => n != "_about"), Palette.AllAccents.Select(a => a.Name));
        foreach (var a in Palette.AllAccents)
        {
            var j = root.GetProperty("accents").GetProperty(a.Name);
            Assert.Equal(j.GetProperty("label").GetString(), a.Label);
            foreach (var (theme, s) in new[] { ("dark", a.Dark), ("light", a.Light) })
                foreach (var (name, token) in new[] { ("accent", s.Accent), ("accentHover", s.AccentHover), ("accentPress", s.AccentPress), ("accentSoft", s.AccentSoft), ("accentMuted", s.AccentMuted), ("onAccent", s.OnAccent) })
                    Assert.Equal(Parse(j.GetProperty(theme).GetProperty(name)), token);
        }
    }

    // ---- old choices keep their colour ---------------------------------------------------------------

    [Theory]
    [InlineData(null, null, "dark", "crimson")]
    [InlineData("dark", null, "dark", "crimson")]
    [InlineData("light", null, "light", "crimson")]
    [InlineData("midnight", null, "dark", "blue")]
    [InlineData("sunset", null, "dark", "yellow")]
    [InlineData("midnight", "pink", "dark", "pink")]
    [InlineData("light", "teal", "light", "teal")]
    [InlineData("dark", "not-a-colour", "dark", "crimson")]
    [InlineData("not-a-theme", "green", "dark", "green")]
    public void SavedChoicesStillWork(string? theme, string? accent, string wantTheme, string wantAccent) =>
        Assert.Equal((wantTheme, wantAccent), Palette.Resolve(theme, accent));

    [Fact]
    public void SettingsFromAnOlderVersionHaveNoAccentYet()
    {
        using var t = new TempDir(); var file = Path.Combine(t.Path, "settings.json");
        File.WriteAllText(file, """{ "theme": "sunset", "installId": "abc" }""");
        var s = AppSettings.Load(file);
        Assert.Null(s.Accent);
        Assert.Equal(("dark", "yellow"), Palette.Resolve(s.Theme, s.Accent));
        s.Accent = "green"; s.Save();
        Assert.Equal("green", AppSettings.Load(file).Accent);
    }

    [AvaloniaFact]
    public void PickingALookAppliesItAndSavesIt()
    {
        using var t = Shot.Seed();
        AppServices.Settings.Theme = "midnight";
        var vm = new AppSettingsViewModel();
        Assert.Equal("dark", vm.Themes.Single(x => x.Selected).Name);
        Assert.Equal("blue", vm.Accents.Single(x => x.Selected).Name);
        vm.Themes.Single(x => x.Name == "light").PickCommand.Execute(null);   // the theme changes, the blue stays
        Assert.Equal(("light", "blue"), (AppServices.Settings.Theme, AppServices.Settings.Accent));
        vm.Accents.Single(x => x.Name == "teal").PickCommand.Execute(null);
        Assert.Equal(("light", "teal"), (AppServices.Settings.Theme, AppServices.Settings.Accent));
        Assert.Equal("teal", vm.Accents.Single(x => x.Selected).Name);
        Assert.Equal(Palette.Make("light", "teal").Accents.Accent.Color, ((ISolidColorBrush)App.Resources["Cp.Accent"]!).Color);
        Assert.Equal(Avalonia.Styling.ThemeVariant.Light, App.RequestedThemeVariant);
        Palette.Dark.Apply(App);
    }

    // ---- nothing points at a colour that isn't there -------------------------------------------------

    [AvaloniaFact]
    public void EveryColourNameTheScreensUseExists()
    {
        Palette.Dark.Apply(App);
        var missing = new SortedSet<string>();
        foreach (var (file, text) in Sources(".axaml", ".cs"))
        {
            if (file.EndsWith("Palette.cs")) continue;
            foreach (Match m in Regex.Matches(text, @"(?:DynamicResource |StaticResource |"")(Cp\.[A-Za-z0-9.]+)"))
                if (!App.TryGetResource(m.Groups[1].Value, App.ActualThemeVariant, out _)) missing.Add($"{m.Groups[1].Value} in {file}");
        }
        Assert.Empty(missing);
    }

    /// <summary>Two see-through panes on top of each other would hide the picture, so only the two pane styles may paint them.</summary>
    [Fact]
    public void ThePanesArePaintedOnce()
    {
        var bad = Sources(".axaml", ".cs").Where(s => !s.File.EndsWith("Palette.cs") && !s.File.EndsWith("DesignTokens.cs"))
            .SelectMany(s => Regex.Matches(s.Text, @"Cp\.(Bg|Surface|PaneSidebar|PaneContent)\b(?!\d)").Select(m => (s.File, m.Value))).ToList();
        Assert.Equal([("PaneSidebar"), ("PaneContent")], bad.Select(b => b.Value[3..]));
        Assert.All(bad, b => Assert.EndsWith("Controls.axaml", b.File));
    }

    // ---- glass ---------------------------------------------------------------------------------------

    [Theory]
    [InlineData(false, false, true)] [InlineData(true, false, false)] [InlineData(false, true, false)] [InlineData(true, true, false)]
    public void GlassIsOffForLightModeAndHighContrast(bool lightMode, bool highContrast, bool want) => Assert.Equal(want, Palette.GlassWanted(lightMode, highContrast));

    [AvaloniaFact]
    public void WithoutGlassThePanesAreSolidAndThePictureIsGone()
    {
        using var t = Shot.Seed();
        Palette.Dark.Apply(App, glass: false);
        Assert.Equal(1, ((ISolidColorBrush)App.Resources["Cp.PaneContent"]!).Color.A / 255.0);
        Assert.IsNotType<ImageBrush>(App.Resources["Cp.Picture"]);
        var w = new MainWindow { Width = 1180, Height = 780 };
        Shot.Save(w, "noglass"); w.Close();
        Palette.Dark.Apply(App);
        Assert.IsType<ImageBrush>(App.Resources["Cp.Picture"]);
    }

    // ---- readable ------------------------------------------------------------------------------------

    readonly record struct Rgb(double R, double G, double B)
    {
        public static Rgb Of(Token t) => new((t.Rgb >> 16 & 255) / 255.0, (t.Rgb >> 8 & 255) / 255.0, (t.Rgb & 255) / 255.0);
        public Rgb Under(Token t) { var o = Of(t); var a = t.Alpha; return new(o.R * a + R * (1 - a), o.G * a + G * (1 - a), o.B * a + B * (1 - a)); }
        static double L(double c) => c <= 0.04045 ? c / 12.92 : Math.Pow((c + 0.055) / 1.055, 2.4);
        public double Luminance => 0.2126 * L(R) + 0.7152 * L(G) + 0.0722 * L(B);
        public double Contrast(Rgb o) { var (a, b) = (Luminance, o.Luminance); return (Math.Max(a, b) + 0.05) / (Math.Min(a, b) + 0.05); }
    }

    /// <summary>The darkest and the brightest spot of the picture we ship, and flat (no picture).</summary>
    static List<Rgb> Behind(bool light)
    {
        using var img = SKBitmap.Decode(Path.Combine(AppDir, "Assets", $"backdrop-{(light ? "light" : "dark")}.jpg"));
        Rgb lo = new(1, 1, 1), hi = new(0, 0, 0);
        for (var y = 0; y < img.Height; y += 4)
            for (var x = 0; x < img.Width; x += 4)
            {
                var p = img.GetPixel(x, y); var c = new Rgb(p.Red / 255.0, p.Green / 255.0, p.Blue / 255.0);
                if (c.Luminance < lo.Luminance) lo = c;
                if (c.Luminance > hi.Luminance) hi = c;
            }
        return [lo, hi];
    }

    /// <summary>4.5 to 1 is the accepted minimum for normal text. Checked on the real picture, through the real glass, for every accent.</summary>
    [Fact]
    public void EveryTextIsReadableOnEverySurface()
    {
        var bad = new List<string>();
        void Need(string what, Rgb on, Token text) { var c = on.Under(text).Contrast(on); if (c < 4.5) bad.Add($"{what}: {c:0.00}"); }
        foreach (var accent in Palette.AllAccents)
            foreach (var p in new[] { Palette.Make("dark", accent.Name), Palette.Make("light", accent.Name) })
            {
                var theme = (p.IsLight ? "light " : "dark ") + accent.Name;
                var a = p.Accents;
                var bases = Behind(p.IsLight).SelectMany(b => new[] { ("sidebar", b.Under(p.Surface)), ("page", b.Under(p.Bg)) }).Append(("solid", Rgb.Of(p.Solid))).ToList();
                foreach (var (name, b) in bases)
                {
                    foreach (var (surface, on) in new[] { (name, b), (name + " card", b.Under(p.Surface2)), (name + " hover", b.Under(p.Surface3)), (name + " selected", b.Under(p.Surface4)), (name + " field", b.Under(p.Field)), ("menu", b.Under(p.Overlay)) })
                    {
                        Need($"{theme} ink on {surface}", on, p.Ink); Need($"{theme} inkDim on {surface}", on, p.InkDim);
                        if (!surface.EndsWith("selected")) Need($"{theme} inkFaint on {surface}", on, p.InkFaint);
                    }
                    var card = b.Under(p.Surface2);
                    foreach (var (state, soft, tint) in new[] { ("ok", p.OkSoft, p.Ok), ("warn", p.WarnSoft, p.Warn), ("bad", p.BadSoft, p.Bad), ("info", p.InfoSoft, p.Info) })
                    { Need($"{theme} {state} on {name} card", card, soft); Need($"{theme} {state} badge on {name} card", card.Under(tint with { Alpha = 0.12 }), soft); }
                    Need($"{theme} accent words on {name} card", card, a.AccentSoft); Need($"{theme} accent badge on {name} card", card.Under(a.AccentMuted), a.AccentSoft);
                    Need($"{theme} danger button on {name} card", card.Under(p.Danger), p.OnDanger); Need($"{theme} danger button hover on {name} card", card.Under(p.DangerHover), p.OnDanger);
                    var con = b.Under(p.Console);
                    foreach (var (n, c) in new[] { ("ink", p.ConsoleInk), ("dim", p.ConsoleDim), ("faint", p.ConsoleFaint), ("ok", p.ConsoleOk), ("warn", p.ConsoleWarn), ("bad", p.ConsoleBad), ("accent", p.ConsoleAccent) }) Need($"{theme} console {n}", con, c);
                }
                foreach (var (n, fill) in new[] { ("button", a.Accent), ("button hover", a.AccentHover), ("button pressed", a.AccentPress) }) Need($"{theme} {n}", Rgb.Of(fill), a.OnAccent);
            }
        Assert.True(bad.Count == 0, string.Join("\n", bad.Distinct().Take(60)));
    }

    // ---- pictures ------------------------------------------------------------------------------------

    [AvaloniaFact]
    public void TheFontIsAlloInFourWeights()
    {
        Palette.Dark.Apply(App);
        foreach (var w in new[] { FontWeight.Normal, FontWeight.Medium, FontWeight.SemiBold, FontWeight.Bold })
        {
            Assert.True(App.TryGetResource("Cp.FontBody", App.ActualThemeVariant, out var f));
            Assert.True(FontManager.Current.TryGetGlyphTypeface(new Typeface((FontFamily)f!, weight: w), out var g));
            Assert.StartsWith("Allo", g!.FamilyName); Assert.Equal(w, g.Weight);
        }
    }

    [AvaloniaFact]
    public void ChangingTheLookLiveIsTheSameAsStartingWithIt()
    {
        using var t = Shot.Seed();
        ToastService.Shared.Clear();   // other tests leave some behind
        MainWindow Open() { var w = new MainWindow { Width = 1180, Height = 780 }; var rec = AppServices.Store.All[0]; ((MainViewModel)w.DataContext!).Open(rec.Id, ServerSection.Console); return w; }
        AppServices.Processes.Runtime(AppServices.Store.All[0].Id).Push(LogStream.Stdout, "[12:00:03] [Server thread/WARN]: Can't keep up!");
        Palette.Dark.Apply(App);
        var live = Open(); Shot.Save(live, "live-before");
        Palette.Make("light", "teal").Apply(App);
        Shot.Settle();                 // buttons fade from one colour to the next
        var after = Shot.Save(live, "live-after"); live.Close();
        var fresh = Open(); var want = Shot.Save(fresh, "live-fresh"); fresh.Close();
        Palette.Dark.Apply(App);
        Assert.InRange(Shot.BiggestDifference(want, after), 0, 4);       // out of 255: a finished fade may round the other way
    }

    [AvaloniaTheory]
    [InlineData("dark")] [InlineData("light")]
    public void EverySectionRenders(string theme)
    {
        using var t = Shot.Seed();
        var rec = AppServices.Store.All[2]; var rt = AppServices.Processes.Runtime(rec.Id);
        rt.Push(LogStream.Stdout, "[12:00:09] [Server thread/INFO]: Steve joined the game"); rt.Push(LogStream.Stdout, "[12:00:10] [Server thread/INFO]: <Steve> hello");
        Palette.Make(theme).Apply(App);
        foreach (var s in Enum.GetValues<ServerSection>().Where(s => s.AppliesTo(rec.ServerType)))
        {
            var w = new MainWindow { Width = 1180, Height = 780 };
            ((MainViewModel)w.DataContext!).Open(rec.Id, s);
            Assert.True(new FileInfo(Shot.Save(w, $"{theme}-{s.ToString().ToLowerInvariant()}")).Length > 5000);
            w.Close();
        }
        foreach (var (name, open) in new (string, Func<Window>)[] { ("lock", () => new LockWindow()), ("overview", () => new MainWindow { Width = 900, Height = 600 }), ("settings", () => { var w = new MainWindow { Width = 1180, Height = 780 }; ((MainViewModel)w.DataContext!).ShowSettings(); return w; }) })
        {
            var w = open(); Shot.Save(w, $"{theme}-{name}"); w.Close();
        }
        Palette.Dark.Apply(App);
    }
}
