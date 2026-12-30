using System.Windows;
using System.Windows.Input;

namespace Mensola;

static class Program
{
    // A second start brings back a bar that was hidden, and opens the settings.
    [STAThread]
    static int Main()
    {
        // Host.Run leaves the folder that Mensola was started in, so a relative path has to be settled first.
        if (Environment.GetEnvironmentVariable("MENSOLA_SNAPSHOT") is { Length: > 0 } p) Environment.SetEnvironmentVariable("MENSOLA_SNAPSHOT", System.IO.Path.GetFullPath(p));
        return Host.Run("Mensola", Start, () => { if (Shelf.HiddenByUser) Shelf.Hide(false); SettingsWindow.Show(); });
    }

    static void Start()
    {
        AppState.FirstApps = Apps.First; App.Store = new(Host.DataFolder) { Problem = m => { Host.Log("could not save: " + m); App.Say("Mensola could not save", m); } }; PrivateWidgets.Start(); Look.Apply();
        if (Host.Env("SNAPSHOT") is { } path) { Samples.Draw(Host.Env("SHOW") ?? "bar", path); return; }
        if (!App.Store.Saved) Host.Log("could not save the first time");
        var tray = new Tray("\uE90E", "Mensola", Menus.Tray); App.Say = tray.Say;
        Shelf.Start(); Rounds.Start(); Clips.Start(); NowPlaying.Start();
        if (!Messages.HotKey(Native.MOD_CONTROL | Native.MOD_ALT, Key.M, () => Shelf.Hide(!Shelf.HiddenByUser))) Host.Log("Ctrl+Alt+M is taken by another program");
    }
}
