using Avalonia;
using Avalonia.Media;
using Avalonia.Platform;
using CraftPanel.Core;
using CraftPanel.Core.Performance;

namespace CraftPanel.App.Services;

/// <summary>One colour value: <c>0xRRGGBB</c> plus how see-through it is (1 = solid).</summary>
public readonly record struct Token(uint Rgb, double Alpha = 1)
{
    /// <summary>This colour painted on a solid one, as one solid colour.</summary>
    public Token On(Token below)
    {
        uint Mix(int shift, uint top, uint under, double a) => (uint)Math.Round((top >> shift & 255) * a + (under >> shift & 255) * (1 - a)) << shift;
        return new(Mix(16, Rgb, below.Rgb, Alpha) | Mix(8, Rgb, below.Rgb, Alpha) | Mix(0, Rgb, below.Rgb, Alpha));
    }

    public Color Color => Color.FromArgb((byte)Math.Round(Alpha * 255), (byte)(Rgb >> 16), (byte)(Rgb >> 8), (byte)Rgb);
    public IBrush Brush => new SolidColorBrush(Color);
}

/// <summary>A theme with its accent. The values are in <c>DesignTokens.cs</c>, generated from <c>docs/design-tokens.json</c>, the same file the Mac app uses.</summary>
public sealed partial record Palette
{
    public static readonly string[] Themes = ["dark", "light"];

    /// <summary>What a saved choice means today. The old Midnight and Sunset themes were Dark with another accent, so they become exactly that.</summary>
    public static (string Theme, string Accent) Resolve(string? theme, string? accent)
    {
        var chosen = AllAccents.Any(a => a.Name == accent) ? accent : null;
        return theme switch
        {
            "midnight" => ("dark", chosen ?? "blue"),
            "sunset" => ("dark", chosen ?? "yellow"),
            "light" => ("light", chosen ?? "crimson"),
            _ => ("dark", chosen ?? "crimson"),
        };
    }

    public static Palette Make(string? theme, string? accent = null)
    {
        var (t, a) = Resolve(theme, accent);
        var shades = AllAccents.First(x => x.Name == a);
        return t == "light" ? Light with { Accents = shades.Light } : Dark with { Accents = shades.Dark };
    }

    /// <summary>Raised after a palette is applied (views that cached brushes rebuild).</summary>
    public static event Action? Changed;

    /// <summary>Glass costs a little graphics power and some people can't read on it, so Light mode and high contrast turn it off.</summary>
    public static bool GlassWanted(bool lightMode, bool highContrast) => !lightMode && !highContrast;

    /// <summary>Puts on the look saved in settings. Called at start-up and whenever something it depends on changes.</summary>
    public static void ApplyChosen(Application app, AppSettings s)
    {
        var light = LightMode.Decide(LightMode.Parse(s.LightMode), SystemMemory.Current(), LightMode.IsRemoteSession()).Active;
        var contrast = app.PlatformSettings?.GetColorValues().ContrastPreference == ColorContrastPreference.High;
        Make(s.Theme, s.Accent).Apply(app, GlassWanted(light, contrast));
    }

    /// <summary>Writes every token into Application resources as <c>Cp.Name</c> (brush) and <c>Cp.Name.Color</c>; <c>DynamicResource</c> users update live.</summary>
    public void Apply(Application app, bool glass = true)
    {
        void Set(string key, Token t) { app.Resources[$"Cp.{key}.Color"] = t.Color; app.Resources[$"Cp.{key}"] = t.Brush; }
        foreach (var (name, token) in All()) Set(name, token);
        var a = Accents;
        Set("AccentLine", a.Accent with { Alpha = 0.25 }); Set("AccentRing", a.Accent with { Alpha = 0.4 });
        Set("Ok12", Ok with { Alpha = 0.12 }); Set("Warn12", Warn with { Alpha = 0.12 }); Set("Bad12", Bad with { Alpha = 0.12 }); Set("Info12", Info with { Alpha = 0.12 });
        Set("Ok35", OkSoft with { Alpha = 0.35 }); Set("Warn35", WarnSoft with { Alpha = 0.35 }); Set("Bad35", BadSoft with { Alpha = 0.35 }); Set("Info35", InfoSoft with { Alpha = 0.35 }); Set("Ink35", InkDim with { Alpha = 0.35 });
        Set("Placeholder", Ink with { Alpha = 0.6 });      // example text in an empty field: just UI's strength for it
        // Menus, lists and notices. just UI blurs what is behind them; we don't, and at 96% the words behind would show through.
        Set("OverlayFill", Overlay.On(Solid));
        // The two panes and the picture behind them. Only MainWindow uses these, once each: two see-through panes on top of each other would hide the picture.
        Set("PaneSidebar", glass ? Surface : Solid); Set("PaneContent", glass ? Bg : Solid);
        // The one light in the app: a running server's dot.
        app.Resources["Cp.OkGlow"] = new BoxShadows(new BoxShadow { Blur = 6, Color = (Ok with { Alpha = 0.55 }).Color });
        app.Resources["Cp.Picture"] = glass ? Picture(IsLight) : Brushes.Transparent;
        // Avalonia's own parts (focus ring, drop-down lists, menus, tips) take the same colours.
        void Fluent(string key, Token t) => app.Resources[key] = t.Brush;
        Fluent("SystemControlFocusVisualPrimaryBrush", Focus); Fluent("SystemControlFocusVisualSecondaryBrush", Focus with { Alpha = 0 });
        foreach (var k in (string[])["ComboBoxDropDownBackground", "MenuFlyoutPresenterBackground", "FlyoutPresenterBackground", "ToolTipBackground"]) Fluent(k, Overlay.On(Solid));
        foreach (var k in (string[])["ComboBoxDropDownBorderBrush", "MenuFlyoutPresenterBorderBrush", "FlyoutBorderThemeBrush", "ToolTipBorderBrush"]) Fluent(k, Line);
        foreach (var k in (string[])["ComboBoxItemBackgroundSelected", "ComboBoxItemBackgroundSelectedUnfocused", "ComboBoxItemBackgroundSelectedPointerOver", "ComboBoxItemBackgroundSelectedPressed"]) Fluent(k, Surface4);
        foreach (var k in (string[])["ComboBoxItemBackgroundPointerOver", "MenuFlyoutItemBackgroundPointerOver", "MenuFlyoutItemBackgroundPressed"]) Fluent(k, Surface3);
        // Fluent's own accent, so selection and checked toggles follow the theme.
        app.Resources["SystemAccentColor"] = a.Accent.Color;
        app.Resources["SystemAccentColorLight1"] = a.AccentHover.Color;
        app.Resources["SystemAccentColorLight2"] = a.AccentSoft.Color;
        app.Resources["SystemAccentColorDark1"] = a.AccentPress.Color;
        app.RequestedThemeVariant = IsLight ? Avalonia.Styling.ThemeVariant.Light : Avalonia.Styling.ThemeVariant.Dark;
        Changed?.Invoke();
    }

    static readonly Dictionary<bool, ImageBrush> Pictures = [];
    /// <summary>Our own cube, blurred once in advance (<c>scripts/make_backdrop.sh</c>). Live blur would cost graphics power while a game server is running.</summary>
    static ImageBrush Picture(bool light)
    {
        if (!Pictures.TryGetValue(light, out var b))
            Pictures[light] = b = new ImageBrush(new Avalonia.Media.Imaging.Bitmap(AssetLoader.Open(new Uri($"avares://CraftPanel/Assets/backdrop-{(light ? "light" : "dark")}.jpg")))) { Stretch = Stretch.UniformToFill };
        return b;
    }
}
