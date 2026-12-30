using System.Windows;
using System.Windows.Media;

namespace Mensola;

sealed record Tone(Brush Fill, Brush Text, Brush Accent);
/// What the face of a tile needs to know to draw itself. K is the size of the bar, 1 for medium.
sealed record TileLook(double K, bool Side, string Size, Tone Tone) { public bool Compact => Size == "compact"; public bool Wide => Size == "wide"; }

/// Colours. Each widget has one accent: blue, orange, red, green, indigo, grey.
static class Look
{
    public static readonly (string Value, string Label)[] Themes = [("system", "System"), ("light", "Light"), ("dark", "Dark"), ("vivid", "Vivid")];
    static readonly string? given = Host.Env("LOOK");
    static readonly uint[] light = [0x0067D6, 0xD97700, 0xE0362B, 0x1F9D48, 0x5856D6, 0x6E6E73], dark = [0x4CA6FF, 0xFFA726, 0xFF6259, 0x3DD968, 0x9A97FF, 0xA6A6AB];
    static readonly (uint Fill, uint Text)[] vivid = [(0x0A6CFF, 0xFFFFFF), (0xFFB020, 0x2B1A00), (0xFF5A4F, 0x2A0300), (0x30C760, 0x04260F), (0x5E5CE6, 0xFFFFFF), (0x3A3A3C, 0xFFFFFF)];

    public static Brush Solid(uint v, double alpha = 1) { var b = new SolidColorBrush(Color.FromArgb((byte)Math.Round(alpha * 255), (byte)(v >> 16), (byte)(v >> 8), (byte)v)); b.Freeze(); return b; }
    public static Brush Hex(string s) => Solid(uint.TryParse(s.TrimStart('#'), System.Globalization.NumberStyles.HexNumber, null, out uint v) ? v : 0);
    public static Brush Accent(int tone) => Solid((Theme.Dark ? dark : light)[tone]);
    public static Tone Of(int tone)
    {
        if (SystemParameters.HighContrast) return new(SystemColors.WindowBrush, SystemColors.WindowTextBrush, SystemColors.WindowTextBrush);
        if (App.State.Theme == "vivid") { var (f, t) = vivid[tone]; return new(Solid(f), Solid(t), Solid(t)); }
        return Theme.Dark ? new(Solid(0xFFFFFF, 0.1), Solid(0xFFFFFF), Accent(tone)) : new(Solid(0xFFFFFF, 0.72), Solid(0x1A1A1A), Accent(tone));
    }
    /// Everything that a drawing depends on besides its content.
    public static string Signature => $"{App.State.Theme} {Theme.Dark} {SystemParameters.HighContrast} {App.State.Size} {App.State.Edge}";

    /// The theme of the settings goes to WPF and to the Kit, which asks for MENSOLA_LOOK.
    public static void Apply()
    {
        var want = given ?? App.State.Theme switch { "light" => "light", "dark" or "vivid" => "dark", _ => null };
        Environment.SetEnvironmentVariable("MENSOLA_LOOK", want); Application.Current.ThemeMode = want switch { "light" => ThemeMode.Light, null => ThemeMode.System, _ => ThemeMode.Dark };
    }
}
