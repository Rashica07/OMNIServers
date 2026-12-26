using Avalonia.Automation;
using Avalonia.Controls.Primitives;

namespace CraftPanel.App.Controls;

/// <summary>
/// just UI's switch, 54 × 34 (its look is in Styles/Controls.axaml). In a <see cref="SettingRow"/> the whole row flips it,
/// so there is no small target to hit, and the row's title is what a screen reader says. The same as CPSwitchRow in the Mac app.
/// </summary>
public class Switch : ToggleButton
{
    protected override Type StyleKeyOverride => typeof(Switch);
}
