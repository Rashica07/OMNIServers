using Avalonia.Data.Converters;

namespace CraftPanel.App.Controls;

/// <summary>How wide the middle of a number field is: room for its largest number. The same rule as <c>CPStepper</c> in the Mac app.</summary>
public static class NumberRoom
{
    public static double For(decimal largest) => Math.Max(34, decimal.Truncate(Math.Abs(largest)).ToString("0").Length * 9 + 10);
    public static readonly IValueConverter ForLargest = new FuncValueConverter<decimal, double>(For);
}
