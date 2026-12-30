using System.IO;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Windows.Media.Control;
using Status = Windows.Media.Control.GlobalSystemMediaTransportControlsSessionPlaybackStatus;

namespace Mensola;

/// What is playing, from the media sessions of Windows: the same source as its own media controls, so almost every
/// player and browser works. It never starts a player, and there is nothing to poll.
static class NowPlaying
{
    public sealed record Track(string App, string Title, string Artist, bool Playing, BitmapSource? Cover, bool Previous = true, bool Next = true);
    public static Track? Current;
    static readonly Dispatcher dispatcher = Dispatcher.CurrentDispatcher;
    static GlobalSystemMediaTransportControlsSessionManager? manager; static GlobalSystemMediaTransportControlsSession? session; static int turn; static bool on;

    public static void Start() { App.Store.Changed += Adjust; Adjust(); }
    static void Adjust()
    {
        bool use = App.State.Uses("media"); if (use == on) return; on = use;
        App.Run(async () =>
        {
            if (manager == null) { var m = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync(); if (manager == null) { manager = m; m.CurrentSessionChanged += (_, _) => Soon(); m.SessionsChanged += (_, _) => Soon(); } }
            Soon();
        });
    }
    static void Soon() => dispatcher.BeginInvoke(() => App.Run(Read));
    static void Heard(GlobalSystemMediaTransportControlsSession s, object e) => Soon();
    static async Task Read()
    {
        int mine = ++turn; var s = on ? manager?.GetCurrentSession() : null;
        if (!ReferenceEquals(s, session))
        {
            if (session is { } old) { old.MediaPropertiesChanged -= Heard; old.PlaybackInfoChanged -= Heard; }
            session = s; if (s != null) { s.MediaPropertiesChanged += Heard; s.PlaybackInfoChanged += Heard; }
        }
        Track? t = null;
        if (s != null)
            try
            {
                var p = s.GetPlaybackInfo(); if (p.PlaybackStatus is not (Status.Stopped or Status.Closed) && await s.TryGetMediaPropertiesAsync() is { Title.Length: > 0 } m)
                    t = new(AppName(s.SourceAppUserModelId), m.Title, m.Artist is { Length: > 0 } a ? a : m.AlbumArtist ?? "", p.PlaybackStatus == Status.Playing, await Picture(m), p.Controls.IsPreviousEnabled, p.Controls.IsNextEnabled);
            }
            catch (Exception e) { Host.Log("the player did not answer: " + e.Message); } // it closed in the middle of the question
        if (mine != turn) return; // a newer question is on its way
        Current = t; Pulse.Raise();
    }
    static async Task<BitmapSource?> Picture(GlobalSystemMediaTransportControlsSessionMediaProperties m)
    {
        if (m.Thumbnail == null) return null;
        try
        {
            using var s = await m.Thumbnail.OpenReadAsync(); using var i = s.AsStreamForRead(); var ms = new MemoryStream(); await i.CopyToAsync(ms); if (ms.Length == 0) return null; ms.Position = 0;
            var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.StreamSource = ms; b.DecodePixelWidth = 568; b.EndInit(); b.Freeze(); return b;
        }
        catch (Exception e) { Host.Log("the cover could not be read: " + e.Message); return null; }
    }
    static string AppName(string id)
    {
        var n = Native.ShellName(Apps.Folder + id) ?? Path.GetFileName(id).Split('!')[0].Split('_')[0]; if (n.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) n = n[..^4];
        return n == "" ? "the player" : n;
    }
    public static void Tell(string what)
    {
        if (session is not { } s) return;
        App.Run(async () => { _ = what switch { "previous" => await s.TrySkipPreviousAsync(), "next" => await s.TrySkipNextAsync(), _ => await s.TryTogglePlayPauseAsync() }; });
    }
}
