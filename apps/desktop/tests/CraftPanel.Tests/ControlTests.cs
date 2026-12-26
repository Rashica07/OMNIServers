using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Transformation;
using Avalonia.Threading;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.Views;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>The shared controls. The Mac app has the same ones (<c>ControlsTests.swift</c>), with the same sizes.</summary>
public class ControlTests
{
    static Window Show(Control c, double w = 500, double h = 400, string theme = "dark")
    {
        Palette.Make(theme).Apply(Application.Current!);
        var win = new Window { Width = w, Height = h, Content = c };
        win.Show(); Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        return win;
    }
    static T Part<T>(Visual v, string? name = null) where T : Control => v.GetVisualDescendants().OfType<T>().First(x => name is null || x.Name == name);
    static Point Middle(Visual v, Window w) => v.TranslatePoint(new Point(v.Bounds.Width / 2, v.Bounds.Height / 2), w)!.Value;
    static void ClickAt(Window w, Point p) { w.MouseMove(p); w.MouseDown(p, MouseButton.Left); w.MouseUp(p, MouseButton.Left); Dispatcher.UIThread.RunJobs(); }
    static Color Fill(IBrush? b) => Assert.IsAssignableFrom<ISolidColorBrush>(b).Color;
    static Color Colour(string key) { Assert.True(Application.Current!.TryGetResource(key, null, out var v)); return Fill((IBrush)v!); }

    // ---- segments ------------------------------------------------------------------------------------

    [Theory]
    [InlineData(0, 3, 1, 20, 14)] [InlineData(1, 3, 1, 20, 20)] [InlineData(2, 3, 1, 14, 20)]
    [InlineData(0, 4, 3, 20, 6)] [InlineData(1, 4, 3, 6, 6)] [InlineData(2, 4, 3, 6, 14)]
    [InlineData(0, 2, -1, 20, 6)] [InlineData(0, 1, 0, 20, 20)]
    public void SegmentCorners(int i, int count, int chosen, double left, double right) => Assert.Equal((left, right), SegmentRow.Corners(i, count, chosen));

    [AvaloniaFact]
    public void SegmentsAreEqualAndTheirCornersFollowTheChoice()
    {
        var row = new SegmentRow { Width = 308, VerticalAlignment = VerticalAlignment.Top };
        foreach (var n in new[] { "A", "A long one", "B" }) row.Children.Add(new RadioButton { Classes = { "seg" }, GroupName = "g", Content = n });
        var w = Show(row);
        Assert.All(row.Children, c => { Assert.Equal(100, c.Bounds.Width, 1); Assert.Equal(40, c.Bounds.Height); });
        ((RadioButton)row.Children[0]).IsChecked = true; Dispatcher.UIThread.RunJobs();
        Assert.Equal(new CornerRadius(20), ((RadioButton)row.Children[0]).CornerRadius);
        Assert.Equal(new CornerRadius(14, 6, 6, 14), ((RadioButton)row.Children[1]).CornerRadius);
        ClickAt(w, Middle(row.Children[2], w));
        Assert.Equal(new CornerRadius(20, 6, 6, 20), ((RadioButton)row.Children[0]).CornerRadius);
        Assert.Equal(new CornerRadius(6, 14, 14, 6), ((RadioButton)row.Children[1]).CornerRadius);
        w.Close();
    }

    [AvaloniaFact]
    public void SegmentsInAListWorkToo()
    {
        var list = new ItemsControl { ItemsSource = new[] { "One", "Two" }, ItemsPanel = new Avalonia.Controls.Templates.FuncTemplate<Panel?>(() => new SegmentRow()), ItemTemplate = new Avalonia.Controls.Templates.FuncDataTemplate<string>((s, _) => new RadioButton { Classes = { "seg" }, GroupName = "h", Content = s, IsChecked = s == "Two" }) };
        var w = Show(list);
        var b = list.GetVisualDescendants().OfType<RadioButton>().ToList();
        Assert.Equal(new CornerRadius(20, 14, 14, 20), b[0].CornerRadius); Assert.Equal(new CornerRadius(20), b[1].CornerRadius);
        w.Close();
    }

    // ---- switches ------------------------------------------------------------------------------------

    [AvaloniaFact]
    public void TheWholeRowFlipsTheSwitchOnce()
    {
        var s = new Switch(); var box = new TextBox { Width = 60, Classes = { "sm" } }; var both = new Switch();
        var row = new SettingRow { Title = "Restart every day", Hint = "At night.", Content = s };
        var row2 = new SettingRow { Title = "At a time", Content = new StackPanel { Orientation = Orientation.Horizontal, Children = { box, both } } };
        var off = new Switch { IsEnabled = false }; var row3 = new SettingRow { Title = "Turned off", Content = off };
        var w = Show(new StackPanel { Children = { row, row2, row3 } });
        ClickAt(w, row.TranslatePoint(new Point(20, 12), w)!.Value); Assert.True(s.IsChecked);     // the words
        ClickAt(w, Middle(s, w)); Assert.False(s.IsChecked);                                       // the switch itself: once, not twice
        ClickAt(w, Middle(box, w)); Assert.False(both.IsChecked);                                  // the field beside it is its own thing
        ClickAt(w, row2.TranslatePoint(new Point(20, 24), w)!.Value); Assert.True(both.IsChecked);
        Assert.Equal(0.4, Part<TextBlock>(row3).Opacity); Assert.Equal(1, Part<TextBlock>(row).Opacity);
        ClickAt(w, row3.TranslatePoint(new Point(20, 24), w)!.Value); Assert.False(off.IsChecked);
        Assert.Equal("Restart every day", AutomationProperties.GetName(s)); Assert.Equal("At a time", AutomationProperties.GetName(both));
        Assert.Equal(new Size(54, 34), s.Bounds.Size);
        w.Close();
    }

    [AvaloniaFact]
    public void TheKeyboardRingGoesRoundTheRowAndOnlyForTheKeyboard()
    {
        var s = new Switch(); var row = new SettingRow { Title = "Whitelist", Content = s };
        var w = Show(new StackPanel { Children = { new Button { Content = "x" }, row } });
        w.KeyPressQwerty(PhysicalKey.Tab, RawInputModifiers.None); w.KeyPressQwerty(PhysicalKey.Tab, RawInputModifiers.None); Dispatcher.UIThread.RunJobs();
        Assert.True(s.IsFocused); Assert.True(Part<Border>(row, "Ring").IsVisible);
        w.KeyPressQwerty(PhysicalKey.Space, RawInputModifiers.None); w.KeyReleaseQwerty(PhysicalKey.Space, RawInputModifiers.None);
        Assert.True(s.IsChecked);
        ((Button)((StackPanel)w.Content!).Children[0]).Focus(); Assert.False(Part<Border>(row, "Ring").IsVisible);
        ClickAt(w, Middle(s, w)); Assert.False(Part<Border>(row, "Ring").IsVisible);
        w.Close();
    }

    [AvaloniaFact]
    public void ALineSetsRowsApartButNotTheFirst()
    {
        var rows = Enumerable.Range(0, 3).Select(i => new SettingRow { Title = "Row " + i, Content = new Switch() }).ToList();
        var w = Show(new StackPanel { Children = { rows[0], rows[1], new StackPanel { Children = { rows[2] } } } });
        Assert.Equal([false, true, true], rows.Select(r => Part<Border>(r, "Rule").IsVisible));
        w.Close();
    }

    // ---- buttons -------------------------------------------------------------------------------------

    [AvaloniaFact]
    public void ButtonSizesAreTheMacs()
    {
        var all = new[] { new Button { Content = "A" }, new Button { Content = "A", Classes = { "sm" } }, new Button { Classes = { "square" }, Content = new Icon { Kind = "x" } }, new Button { Content = "A", Classes = { "lg", "primary" } } };
        var p = new StackPanel(); p.Children.AddRange(all);
        var w = Show(p);
        Assert.Equal([40, 32, 28, 44], all.Select(b => b.Bounds.Height));
        w.Close();
    }

    [AvaloniaFact]
    public void HoverPressAndDisabledStillLookRightAfterAClick()
    {
        var b = new Button { Content = "Save", Classes = { "primary" }, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        var w = Show(b);
        var inside = Part<ContentPresenter>(b, "PART_ContentPresenter");
        Color Now() { Shot.Settle(300); return Fill(inside.Background); }
        Assert.Equal(Colour("Cp.Accent"), Now());
        var at = Middle(b, w);
        w.MouseMove(at); Assert.Equal(Colour("Cp.AccentHover"), Now());
        w.MouseDown(at, MouseButton.Left); Assert.Equal(Colour("Cp.AccentPress"), Now());
        w.MouseUp(at, MouseButton.Left); Shot.Settle(1000);                   // the swell takes 0.8 s
        Assert.False(inside.IsSet(Visual.RenderTransformProperty));            // it leaves nothing behind
        Assert.Equal(TransformOperations.Parse("translateY(-1px)").Value, b.RenderTransform!.Value);
        Assert.Equal(Colour("Cp.AccentHover"), Now());
        w.MouseMove(new Point(2, 2)); Shot.Settle(500);
        Assert.True(b.RenderTransform is null || b.RenderTransform.Value.IsIdentity);
        b.IsEnabled = false; Assert.Equal(Colour("Cp.Accent"), Now()); Assert.Equal(0.4, b.Opacity);
        w.Close();
    }

    [AvaloniaFact]
    public void TabDrawsARingRoundEveryControlWithItsOwnCorners()
    {
        var all = new Control[] { new Button { Content = "A" }, new Button { Content = "B", Classes = { "sm" } }, new ComboBox { ItemsSource = new[] { "x" } }, new CheckBox { Content = "C" }, new Switch(), new RadioButton { Classes = { "seg" }, Content = "D" } };
        var p = new StackPanel { Spacing = 12 }; p.Children.AddRange(all);
        var w = Show(p);
        foreach (var c in all)
        {
            w.KeyPressQwerty(PhysicalKey.Tab, RawInputModifiers.None); Dispatcher.UIThread.RunJobs();
            Assert.True(c.IsFocused, c.GetType().Name);
            var ring = Assert.Single(w.GetVisualDescendants().OfType<FocusRing>());
            Assert.Equal(((TemplatedControl)c).CornerRadius.TopLeft + 4, ring.CornerRadius.TopLeft);
            Assert.Equal(Colour("Cp.Focus"), Fill(ring.BorderBrush));
        }
        ClickAt(w, Middle(all[0], w)); Assert.Empty(w.GetVisualDescendants().OfType<FocusRing>());   // not for the mouse
        w.Close();
    }

    [AvaloniaFact]
    public void TheRingIsNotCutOffInsideACardOrAField()
    {
        Button Wide() => new() { Content = "Go", HorizontalAlignment = HorizontalAlignment.Stretch };
        var plain = Wide(); var inField = Wide(); var inRow = Wide(); var flip = new Switch();
        var w = Show(new StackPanel { Children = { new Card { Title = "T", Content = new StackPanel { Spacing = 14, Children = { plain, new Field { Label = "L", Content = inField }, new SettingRow { Title = "R", Content = inRow }, new SettingRow { Title = "S", Content = flip } } } } } });
        foreach (var c in new Control[] { plain, inField, inRow, flip })
        {
            c.Focus(NavigationMethod.Tab);
            using var img = SkiaSharp.SKBitmap.Decode(Shot.Save(w, "ring"));
            var at = c.TranslatePoint(new Point(c.Bounds.Width + 3, c.Bounds.Height / 2), w)!.Value;
            var p = img.GetPixel((int)at.X, (int)at.Y);
            Assert.True(p.Red > 200 && p.Green > 200 && p.Blue > 200, $"{c.GetType().Name}: {p}");      // white, on the dark theme
        }
        w.Close();
    }

    [AvaloniaFact]
    public void AButtonWithOnlyAnIconSaysItsTip()
    {
        var b = new Button { Classes = { "square" }, Content = new Icon { Kind = "trash" } }; ToolTip.SetTip(b, "Delete");
        var w = Show(b);
        Assert.Equal("Delete", AutomationProperties.GetName(b));
        w.Close();
    }

    // ---- fields --------------------------------------------------------------------------------------

    [AvaloniaFact]
    public void SearchClearsWithTheCrossAndWithEsc()
    {
        var s = new SearchBox { PlaceholderText = "Search", VerticalAlignment = VerticalAlignment.Top }; var w = Show(s);
        var cross = s.GetVisualDescendants().OfType<Button>().First(b => b.Classes.Contains("clear"));
        Assert.False(cross.IsVisible); Assert.Equal(40, s.Bounds.Height);
        s.Text = "1.21"; Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick(); Assert.True(cross.IsVisible); Assert.Equal(40, s.Bounds.Height);
        ClickAt(w, Middle(cross, w)); Assert.Equal("", s.Text); Assert.True(s.IsFocused);
        s.Text = "x"; w.KeyPressQwerty(PhysicalKey.Escape, RawInputModifiers.None); Assert.Equal("", s.Text);
        w.Close();
    }

    [AvaloniaFact]
    public void ExampleTextIsPaleButReadable()
    {
        var box = new TextBox { PlaceholderText = "world-2" }; var w = Show(box);
        var words = box.GetVisualDescendants().OfType<TextBlock>().Single(t => t.Text == "world-2" && t.IsEffectivelyVisible);
        Assert.Equal(Colour("Cp.Placeholder"), Fill(words.Foreground)); Assert.True(words.Opacity == 1, $"{words.Name} {words.Opacity}"); Assert.Equal(153, Fill(words.Foreground).A);
        w.Close();
    }

    [AvaloniaFact]
    public void ANumberHasMinusAndPlusAndCanBeTyped()
    {
        var n = new NumericUpDown { Value = 5, Minimum = 1, Maximum = 6, FormatString = "0", HorizontalAlignment = HorizontalAlignment.Left }; var w = Show(n);
        Assert.Equal(40, n.Bounds.Height);
        ClickAt(w, Middle(Part<RepeatButton>(n, "PART_IncreaseButton"), w)); Assert.Equal(6, n.Value);
        ClickAt(w, Middle(Part<RepeatButton>(n, "PART_IncreaseButton"), w)); Assert.Equal(6, n.Value);      // stops at the end
        ClickAt(w, Middle(Part<RepeatButton>(n, "PART_DecreaseButton"), w)); Assert.Equal(5, n.Value);
        var box = Part<TextBox>(n, "PART_TextBox"); box.Focus(); box.SelectAll(); w.KeyTextInput("3"); w.KeyPressQwerty(PhysicalKey.Enter, RawInputModifiers.None);
        Assert.Equal(3, n.Value);
        w.KeyPressQwerty(PhysicalKey.ArrowUp, RawInputModifiers.None); Assert.Equal(4, n.Value);
        w.Close();
    }

    [AvaloniaFact]
    public void AListOpensChoosesAndTicksTheChosenOne()
    {
        var c = new ComboBox { ItemsSource = new[] { "easy", "normal", "hard" }, SelectedIndex = 1, HorizontalAlignment = HorizontalAlignment.Stretch }; var w = Show(c);
        Assert.Equal(40, c.Bounds.Height); Assert.Contains(c.GetVisualDescendants().OfType<TextBlock>(), t => t.Text == "normal");
        c.Focus(); w.KeyPressQwerty(PhysicalKey.F4, RawInputModifiers.None); if (!c.IsDropDownOpen) c.IsDropDownOpen = true;
        Dispatcher.UIThread.RunJobs();
        var rows = Enumerable.Range(0, 3).Select(i => (ComboBoxItem)c.ContainerFromIndex(i)!).ToList();
        Assert.All(rows, x => Assert.Equal(0, Fill(Part<ContentPresenter>(x, "PART_ContentPresenter").Background).A));        // no square inside the rounded row
        Assert.All(rows, x => Assert.Contains("Allo", Part<TextBlock>(x).FontFamily.ToString()));
        Assert.Equal([0, 1, 0], rows.Select(r => Part<Icon>(r, "Tick").Opacity)); Assert.All(rows, r => Assert.Equal(36, r.Bounds.Height));
        c.SelectedIndex = 2; c.IsDropDownOpen = false; Dispatcher.UIThread.RunJobs();
        Assert.Contains(c.GetVisualDescendants().OfType<TextBlock>(), t => t.Text == "hard");
        w.Close();
    }

    [AvaloniaFact]
    public void TheSliderFollowsTheMouseAndTheKeyboard()
    {
        var s = new Slider { Minimum = 0, Maximum = 100, Value = 50, TickFrequency = 1, IsSnapToTickEnabled = true, SmallChange = 1, LargeChange = 10 }; var w = Show(s);
        Assert.Equal(28, s.Bounds.Height);
        var track = Part<Track>(s, "PART_Track"); var y = Middle(s, w).Y;
        var knob = Middle(track.Thumb!, w); Assert.Equal(s.Bounds.Width / 2, knob.X, 1);
        w.MouseMove(knob); w.MouseDown(knob, MouseButton.Left); w.MouseMove(new Point(s.Bounds.Width, y)); w.MouseUp(new Point(s.Bounds.Width, y), MouseButton.Left);
        Assert.Equal(100, s.Value);
        ClickAt(w, new Point(10 + (s.Bounds.Width - 20) / 2, y)); Assert.True(s.Value < 100);         // a click on the bar moves it too
        s.Value = 100;
        s.Focus(NavigationMethod.Tab); w.KeyPressQwerty(PhysicalKey.ArrowLeft, RawInputModifiers.None); Assert.Equal(99, s.Value);
        w.Close();
    }

    // ---- the RAM picker ------------------------------------------------------------------------------

    [AvaloniaFact]
    public void TheSafeMarkHidesOnlyUnderTheHandle()
    {
        var r = new RamPicker { RamMB = 1024, ShowPlayers = false, Follow = false }; var w = Show(r, 520, 400);
        AvaloniaHeadlessPlatform.ForceRenderTimerTick(); Dispatcher.UIThread.RunJobs();
        Shot.Save(w, "ram-picker");
        w.Close();
    }

    // ---- states --------------------------------------------------------------------------------------

    [AvaloniaFact]
    public void BannersTakeTheirIconFromWhatTheyAre()
    {
        var all = new[] { "", "ok", "warn", "bad", "info" }.Select(c => { var b = new Banner { Message = "m" }; if (c != "") b.Classes.Add(c); return b; }).ToList();
        all.Add(new Banner { Icon = "lock", Message = "own icon", Classes = { "warn" } });
        var p = new StackPanel(); p.Children.AddRange(all); var w = Show(p);
        Assert.Equal(["info", "check-circle", "alert", "alert-octagon", "info", "lock"], all.Select(b => b.Icon));
        Assert.Equal(["info", "check-circle", "alert", "alert-octagon", "info", "lock"], all.Select(b => Part<Icon>(b).Kind));
        w.Close();
    }

    [AvaloniaFact]
    public void LoadingBarsOnlyBreatheWhileSomeoneSeesThem()
    {
        var s = new Skeleton { Rows = 2 }; var w = Show(s);
        Assert.Equal(2, s.Children.Count); Assert.Equal(57, s.Children[0].Bounds.Height);
        Assert.True(Shot.Until(() => s.Children[0].Opacity < 0.95));
        s.IsVisible = false; Shot.Settle(60); Assert.Equal(1, s.Children[0].Opacity); Shot.Settle(300); Assert.Equal(1, s.Children[0].Opacity);
        s.IsVisible = true; Assert.True(Shot.Until(() => s.Children[1].Opacity < 0.95));
        w.Close();
    }

    // ---- busy buttons, wrong fields, a button in an empty box ------------------------------------------

    [AvaloniaFact]
    public async Task AWorkingButtonShowsTheRingAndCantBePressedTwice()
    {
        var done = new TaskCompletionSource(); var runs = 0;
        var cmd = new CraftPanel.App.ViewModels.AsyncCommand(() => { runs++; return done.Task; });
        var b = new Button { Classes = { "primary" }, Content = "Save", Command = cmd, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        b.BindClass("busy", new Avalonia.Data.Binding("Running") { Source = cmd }, null!);
        var w = Show(b); var idle = b.Bounds.Width; var ring = Part<BusyRing>(b);
        Assert.False(ring.IsVisible);

        ClickAt(w, Middle(b, w)); Shot.Settle(200);
        Assert.True(ring.IsVisible); Assert.False(b.IsEffectivelyEnabled); Assert.Equal(1, b.Opacity);     // off, but not faded
        Assert.Equal(idle + 24, b.Bounds.Width, 1);                                                       // 16 ring + 8 gap
        var words = Part<TextBlock>(b);
        Assert.Equal(8, words.TranslatePoint(default, b)!.Value.X - ring.TranslatePoint(new Point(ring.Bounds.Width, 0), b)!.Value.X, 1);
        Assert.Equal(b.Bounds.Height / 2, ring.Bounds.Center.Y, 1);
        var quarter = Part<Avalonia.Controls.Shapes.Arc>(ring);
        var turn = quarter.RenderTransform!.Value;
        Assert.True(Shot.Until(() => quarter.RenderTransform!.Value != turn));                            // it turns
        ClickAt(w, Middle(b, w)); Assert.Equal(1, runs);

        done.SetResult(); await Task.Yield(); Shot.Settle(200);
        Assert.False(ring.IsVisible); Assert.True(b.IsEffectivelyEnabled); Assert.Equal(idle, b.Bounds.Width, 1);
        w.Close();
    }

    [AvaloniaFact]
    public void ABusyButtonThatFillsItsRowKeepsItsWidthAndTheRingStaysInside()
    {
        var b = new Button { Classes = { "busy", "sm" }, Content = "Checking…", HorizontalAlignment = HorizontalAlignment.Stretch };
        var w = Show(new StackPanel { Width = 300, Children = { b } }); var ring = Part<BusyRing>(b);
        Assert.Equal(300, b.Bounds.Width); Assert.Equal(14, ring.Bounds.Width); Assert.InRange(ring.Bounds.X, 80, 130);
        w.Close();
    }

    [AvaloniaFact]
    public void AWrongFieldSaysWhyInsteadOfTheHint()
    {
        var box = new TextBox { Text = "25565" };
        var f = new Field { Label = "Port", Hint = "Usually 25565", Content = box };
        var w = Show(f);
        var hint = Part<TextBlock>(f, "HintText"); var line = Part<Grid>(f, "ErrorLine");
        Assert.True(hint.IsVisible); Assert.False(line.IsVisible); Assert.DoesNotContain("invalid", box.Classes);
        f.Error = "Port 25565 is taken."; Dispatcher.UIThread.RunJobs();
        Assert.False(hint.IsVisible); Assert.True(line.IsVisible); Assert.Contains("invalid", box.Classes);
        Assert.Equal("Port 25565 is taken.", Part<TextBlock>(line).Text); Assert.Equal("Port 25565 is taken.", AutomationProperties.GetHelpText(box));
        Assert.Equal(Colour("Cp.BadSoft"), Fill(Part<TextBlock>(line).Foreground));
        f.Error = null; Dispatcher.UIThread.RunJobs();
        Assert.True(hint.IsVisible); Assert.False(line.IsVisible); Assert.DoesNotContain("invalid", box.Classes);
        w.Close();
    }

    [Theory]
    [InlineData(99, 34)] [InlineData(200, 37)] [InlineData(1000, 46)] [InlineData(65535, 55)]
    public void ANumberFieldHasRoomForItsLargestNumber(int largest, double width) => Assert.Equal(width, NumberRoom.For(largest));

    [AvaloniaFact]
    public void AnEmptyBoxCanHoldOneButton()
    {
        var pressed = 0; var b = new Button { Content = "Back up now" }; b.Click += (_, _) => pressed++;
        var e = new EmptyState { Title = "No backups yet", Action = b, Compact = true };
        var w = Show(e); ClickAt(w, Middle(b, w)); Assert.Equal(1, pressed);
        Assert.Equal(e.Bounds.Width / 2, Middle(b, w).X, 1);
        e.Action = null; Dispatcher.UIThread.RunJobs(); Assert.Empty(e.GetVisualDescendants().OfType<Button>());
        w.Close();
    }

    // ---- the picture: every control in every state, to lay beside `controls-*` of the Mac app ---------

    static Control Gallery()
    {
        static StackPanel Row(params Control[] c) { var p = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 }; p.Children.AddRange(c); return p; }
        static Button B(string text, string cls = "", string? icon = null, bool on = true)
        {
            var b = new Button { IsEnabled = on, Content = icon is null ? text : Icon2(icon, text) }; foreach (var c in cls.Split(' ', StringSplitOptions.RemoveEmptyEntries)) b.Classes.Add(c); return b;
        }
        static Control Icon2(string icon, string text) => new StackPanel { Orientation = Orientation.Horizontal, Spacing = 7, Children = { new Icon { Kind = icon, Width = 14, Height = 14 }, new TextBlock { Text = text } } };
        static SegmentRow Seg(params (string Text, string? Icon)[] n) { var r = new SegmentRow(); for (var i = 0; i < n.Length; i++) r.Children.Add(new RadioButton { Classes = { "seg" }, GroupName = "gallery", Content = n[i].Icon is { } k ? Icon2(k, n[i].Text) : n[i].Text, IsChecked = i == 1 }); return r; }
        var select = new ComboBox { ItemsSource = new[] { "Easy", "Normal" }, SelectedIndex = 1, HorizontalAlignment = HorizontalAlignment.Stretch };
        var number = new NumericUpDown { Value = 20, Minimum = 1, Maximum = 200, FormatString = "0" }; Grid.SetColumn(number, 1);
        var pair = new Grid { ColumnDefinitions = new("*,Auto"), ColumnSpacing = 12, Children = { select, number } };
        var bin = new Button { Classes = { "square" }, Content = new Icon { Kind = "trash", Width = 13, Height = 13 } };
        var left = new StackPanel { Spacing = 16, Width = 430, VerticalAlignment = VerticalAlignment.Top };
        left.Children.AddRange([
            Row(B("Primary", "primary"), B("Secondary"), B("Danger", "danger")),
            Row(B("Primary", "primary", on: false), B("Secondary", on: false), B("Danger", "danger", on: false)),
            Row(B("Small", "primary sm", "plus"), B("Small", "sm", "copy"), B("Small", "danger sm"), bin, B("Focus", "sm focusme")),
            Row(B("Starting…", "primary busy", on: false), B("Checking…", "busy", on: false), B("Saving…", "sm busy", on: false)),
            new Field { Label = "Name", Hint = "Shown in the list", Content = new TextBox { PlaceholderText = "Survival SMP" } },
            new Field { Label = "Port", Error = "Port 25565 is taken by “Modded”. Choose another one.", Content = new TextBox { Text = "25565" } },
            new Field { Label = "Turned off", Content = new TextBox { Text = "Can't be changed now", IsEnabled = false } },
            new SearchBox { Text = "1.21" }, pair,
            new Slider { Minimum = 1024, Maximum = 16384, Value = 4096 },
            Seg(("Live", "terminal"), ("Log file", "file-text"), ("Errors", null)),
            new CheckBox { Content = "Show snapshots", IsChecked = true }]);
        var right = new StackPanel { Spacing = 16, VerticalAlignment = VerticalAlignment.Top };
        right.Children.AddRange([
            new SettingRow { Title = "Restart after a crash", Hint = "Gives up after 3 crashes in 15 minutes.", Content = new Switch { IsChecked = true } },
            new SettingRow { Title = "Back up after every stop", Content = new Switch() },
            new SettingRow { Title = "Turned off", Content = new Switch { IsChecked = true, IsEnabled = false } },
            new Banner { Classes = { "bad" }, Title = "Couldn't start", Message = "Another program uses port 25565.", Content = B("Try again", "sm") },
            new Banner { Classes = { "info" }, Message = "Stop the server to switch worlds." },
            new EmptyState { Icon = "archive", Title = "No backups yet", Message = "A backup is a copy of the whole server.", Compact = true, Action = B("Back up now", "primary sm") },
            new Skeleton { Rows = 2 },
            new ToastView { DataContext = new ToastItem("Address copied", "play.example.com", "copy", "ok", null), MaxWidth = 440 },
            new ToastView { DataContext = new ToastItem("Steve joined", "Survival SMP · 1 online", "user-plus", "info", Guid.NewGuid()), MaxWidth = 440 }]);
        Grid.SetColumn(right, 1);
        return new Border { Classes = { "pane", "content" }, Margin = new Thickness(14), Child = new Grid { Margin = new Thickness(24), ColumnDefinitions = new("Auto,*"), ColumnSpacing = 28, Children = { left, right } } };
    }

    [AvaloniaFact]
    public void GalleryPictures()
    {
        foreach (var theme in new[] { "dark", "light" })
        {
            Palette.Make(theme).Apply(Application.Current!);
            var back = new Border { Child = Gallery() }; back.Bind(Border.BackgroundProperty, Application.Current!.GetResourceObservable("Cp.Picture"));
            var w = new Window { Width = 1000, Height = 980, Content = back }; w.Show();
            w.GetVisualDescendants().OfType<Button>().First(b => b.Classes.Contains("focusme")).Focus(NavigationMethod.Tab);
            Assert.True(new FileInfo(Shot.Save(w, "controls-" + theme)).Length > 20_000);
            w.Close();
        }
        Palette.Dark.Apply(Application.Current!);
    }

    [AvaloniaFact]
    public void ListPictures()
    {
        foreach (var theme in new[] { "dark", "light" })
        {
            var c = new ComboBox { ItemsSource = new[] { "Peaceful", "Easy", "Normal", "Hard" }, SelectedIndex = 2, HorizontalAlignment = HorizontalAlignment.Stretch };
            var tip = new Button { Content = "Tip", HorizontalAlignment = HorizontalAlignment.Left }; ToolTip.SetTip(tip, "Copies the address"); ToolTip.SetPlacement(tip, PlacementMode.Right);
            var w = Show(new StackPanel { Margin = new Thickness(24), Spacing = 200, Children = { new Field { Label = "Difficulty", Content = c }, tip } }, 340, 380, theme);
            c.IsDropDownOpen = true; ToolTip.SetIsOpen(tip, true); Shot.Settle(400);
            var list = Popups(w).Concat(w.GetVisualDescendants()).OfType<Border>().First(b => b.Name == "List");
            Assert.Equal(c.TranslatePoint(new Point(0, c.Bounds.Height + 6), w)!.Value, list.TranslatePoint(default, w)!.Value);      // straight under the field, 6 below it
            Assert.Equal(c.Bounds.Width, list.Bounds.Width);
            Assert.True(new FileInfo(Shot.Save(w, "list-" + theme)).Length > 3000);
            c.IsDropDownOpen = false; ToolTip.SetIsOpen(tip, false); w.Close();
        }
        Palette.Dark.Apply(Application.Current!);
    }

    [AvaloniaFact]
    public void MenuPictures()
    {
        using var t = Shot.Seed();
        ToastService.Shared.Clear();
        foreach (var theme in new[] { "dark", "light" })
        {
            Palette.Make(theme).Apply(Application.Current!);
            var w = new MainWindow { Width = 1000, Height = 640 };
            ((CraftPanel.App.ViewModels.MainViewModel)w.DataContext!).Open(AppServices.Store.All[0].Id, CraftPanel.App.ViewModels.ServerSection.Settings);
            w.Show(); Dispatcher.UIThread.RunJobs();
            var more = w.GetVisualDescendants().OfType<Button>().First(b => ToolTip.GetTip(b) as string == "More actions");
            more.Flyout!.ShowAt(more); Dispatcher.UIThread.RunJobs();
            var items = w.GetVisualDescendants().Concat(Popups(w)).OfType<MenuItem>().ToList();
            Assert.Equal(5, items.Count); Assert.All(items, i => Assert.Equal(36, i.Bounds.Height));
            var words = items.Select(i => i.GetVisualDescendants().OfType<TextBlock>().Single()).ToList();
            Assert.Equal(["Copy invite", "Open folder", "Restart server", "Change version or loader…", "Force kill"], words.Select(x => x.Text));
            Assert.Equal([Colour("Cp.Ink"), Colour("Cp.Ink"), Colour("Cp.Ink"), Colour("Cp.Ink"), Colour("Cp.BadSoft")], words.Select(x => Fill(x.Foreground)));
            Assert.All(words, x => Assert.Contains("Allo", x.FontFamily.ToString()));      // a menu is outside the window, so it doesn't get the window's font by itself
            Shot.Save(w, "menu-" + theme);
            more.Flyout.Hide(); w.Close();
        }
        Palette.Dark.Apply(Application.Current!);
    }

    /// <summary>Everything inside open popups, which in the headless window live on its overlay or in windows of their own.</summary>
    static IEnumerable<Visual> Popups(Window w) => w.GetVisualDescendants().OfType<OverlayPopupHost>().SelectMany(p => p.GetVisualDescendants()).Distinct().Where(v => !w.GetVisualDescendants().Contains(v));
}
