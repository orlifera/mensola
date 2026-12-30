namespace Mensola.Core;

/// Real pixels, from the top left.
public readonly record struct Box(int X, int Y, int W, int H)
{
    public int Right => X + W; public int Bottom => Y + H;
    public bool Holds(Box b) => b.X >= X && b.Y >= Y && b.Right <= Right && b.Bottom <= Bottom;
    public bool Meets(Box b) => b.X < Right && b.Right > X && b.Y < Bottom && b.Bottom > Y;
    public bool Has(int x, int y) => x >= X && x < Right && y >= Y && y < Bottom;
    public Box Union(Box b) { int x = Math.Min(X, b.X), y = Math.Min(Y, b.Y); return new(x, y, Math.Max(Right, b.Right) - x, Math.Max(Bottom, b.Bottom) - y); }
    public Box Grow(int n) => new(X - n, Y - n, W + 2 * n, H + 2 * n);
}

/// Where the bar and its card go.
public static class Placement
{
    /// The gap around the bar, in units of 1/96 inch.
    public const int Margin = 8;
    public static bool Side(Edge e) => e is Edge.Left or Edge.Right;

    public static Box Bar(int w, int h, Box room, Edge edge, Align align, int margin)
    {
        var a = room.Grow(-margin); w = Math.Min(w, a.W); h = Math.Min(h, a.H);
        int Along(int from, int size, int len) => align switch { Align.Start => from, Align.End => from + size - len, _ => from + (size - len) / 2 };
        int x = edge switch { Edge.Left => a.X, Edge.Right => a.Right - w, _ => Along(a.X, a.W, w) }, y = edge switch { Edge.Top => a.Y, Edge.Bottom => a.Bottom - h, _ => Along(a.Y, a.H, h) };
        return new(x, y, w, h);
    }
    public static Box Card(int w, int h, Box tile, Box bar, Box room, Edge edge, int margin)
    {
        static int Clamp(int v, int lo, int hi) => Math.Max(lo, Math.Min(Math.Max(lo, hi), v));
        int x = Clamp(tile.X + tile.W / 2 - w / 2, room.X + margin, room.Right - w - margin), y = Clamp(tile.Y + tile.H / 2 - h / 2, room.Y + margin, room.Bottom - h - margin);
        return edge switch { Edge.Bottom => new(x, bar.Y - margin - h, w, h), Edge.Top => new(x, bar.Bottom + margin, w, h), Edge.Left => new(bar.Right + margin, y, w, h), _ => new(bar.X - margin - w, y, w, h) };
    }
    /// Is the pointer pushed against the screen edge, next to the bar?
    public static bool Touches(int x, int y, Box bar, Box screen, Edge edge)
    {
        if (!screen.Has(x, y)) return false; bool inX = x >= bar.X && x <= bar.Right, inY = y >= bar.Y && y <= bar.Bottom;
        return edge switch { Edge.Bottom => inX && y >= screen.Bottom - 2, Edge.Top => inX && y < screen.Y + 2, Edge.Left => inY && x < screen.X + 2, _ => inY && x >= screen.Right - 2 };
    }
    /// The bar slid just off its edge.
    public static Box Away(Box b, Box s, Edge edge) => edge switch { Edge.Bottom => b with { Y = s.Bottom }, Edge.Top => b with { Y = s.Y - b.H }, Edge.Left => b with { X = s.X - b.W }, _ => b with { X = s.Right } };
}

public static class FullScreen
{
    static readonly HashSet<string> shell = ["Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd", "XamlExplorerHostIslandWindow", "MultitaskingViewFrame", "ForegroundStaging", "Windows.UI.Core.CoreWindow"];
    /// A window over the whole display. A maximised one with a title bar is not: with a taskbar that hides, it is just as large.
    public static bool Is(Box window, Box screen, string kind, bool maximised, bool titled) => window.Holds(screen) && !shell.Contains(kind) && !(maximised && titled);
}

public static class Secret
{
    /// Password managers mark what they copy with one of these. mayKeep is the value of CanIncludeInClipboardHistory, if there.
    public static bool Marked(IReadOnlyCollection<string>? formats, int? mayKeep) =>
        formats == null || formats.Count == 0 || mayKeep == 0 || formats.Any(f => f is "ExcludeClipboardContentFromMonitorProcessing" or "Clipboard Viewer Ignore");
}
