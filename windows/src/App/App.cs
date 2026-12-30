using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Threading;

namespace Mensola;

/// What every part of the app needs: the saved state, the time, and a few things to do.
static class App
{
    public static Store<AppState> Store = null!;
    public static AppState State => Store.State;
    public static WidgetData Data => State.Data;
    public static void Edit(Func<WidgetData, WidgetData> change) => Store.Update(s => s.With(change));
    public static void Set(string id, string key, System.Text.Json.Nodes.JsonNode? value) => Store.Update(s => s.Set(id, key, value));

    /// A fixed moment, for pictures.
    public static DateTimeOffset? Frozen;
    public static DateTimeOffset Now => Frozen ?? DateTimeOffset.Now;
    public static DateOnly Today => DateOnly.FromDateTime(Now.DateTime);

    /// A message in the corner of the screen.
    public static Action<string, string> Say = (_, _) => { };

    /// Opens a file or folder by its whole path, a web page, or an app of the Start menu. Never a bare name, which Windows would go looking for.
    public static void Open(string target, string? name = null)
    {
        bool web = Uri.TryCreate(target, UriKind.Absolute, out var u) && u.Scheme is "http" or "https", known = web || target.StartsWith(Apps.Folder) || target == "ms-screenclip:" || Path.IsPathFullyQualified(target);
        try { if (!known) throw new Problem("not a whole path"); Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose(); }
        catch (Exception e) { Host.Log($"could not open something: {e.GetType().Name}"); Say("Mensola could not open " + (name ?? "that"), "It may have been moved or removed."); }
    }
    /// Another program can hold the clipboard for a moment.
    public static bool Copy(string text)
    {
        for (int n = 0; n < 8; n++) try { Clipboard.SetDataObject(text, true); return true; } catch (System.Runtime.InteropServices.COMException) { Thread.Sleep(20); }
        return false;
    }
    /// Runs work that waits for something, and gives what went wrong as a text for the person.
    public static async void Run(Func<Task> work, Action<string>? problem = null)
    {
        try { await work(); }
        catch (Exception e) { if (e is not (Problem or System.Net.Http.HttpRequestException or TaskCanceledException)) Host.Log($"work failed: {e.GetType().Name} {e.Message}"); problem?.Invoke(Problem.Say(e)); }
    }
}

/// Tells everything on show that something may have changed. Many calls in a row make one round.
static class Pulse
{
    static readonly Dispatcher dispatcher = Dispatcher.CurrentDispatcher; static int due;
    public static event Action? Moved;
    public static void Raise() { if (Interlocked.Exchange(ref due, 1) == 0) dispatcher.BeginInvoke(DispatcherPriority.Normal, () => { due = 0; Moved?.Invoke(); }); }
}

/// A remembered answer from the network for one widget, shared by its tile on every display and its card.
sealed class Feed<T>
{
    string key = ""; DateTime at; bool busy;
    public T? Value { get; private set; }
    public bool Has { get; private set; }
    public string? Error { get; private set; }
    /// Keeps it fresh for as long as somebody keeps asking.
    public Feed<T> Want(string key, double seconds, Func<Task<T>> work)
    {
        if (App.Frozen != null) return this;
        if (key != this.key) { this.key = key; Value = default; Has = false; Error = null; at = default; busy = false; }
        if (key == "" || busy || Shelf.HiddenByUser || (DateTime.UtcNow - at).TotalSeconds is var age && age >= 0 && age < (Error == null ? seconds : 60) - 1) return this;
        busy = true; Load(key, work); return this;
    }
    async void Load(string key, Func<Task<T>> work)
    {
        T? v = default; string? wrong = null; try { v = await work(); } catch (Exception e) { wrong = Problem.Say(e); }
        if (key != this.key) return; // asked for something else in the meantime
        busy = false; at = DateTime.UtcNow; Error = wrong; if (wrong == null) { Value = v; Has = true; }
        Pulse.Raise();
    }
    /// An invented answer, for pictures.
    public void Show(T v) { Value = v; Has = true; }
}
static class Feeds
{
    static readonly Dictionary<string, object> all = [];
    public static Feed<T> Of<T>(string id) { if (all.GetValueOrDefault(id) is Feed<T> f) return f; var n = new Feed<T>(); all[id] = n; return n; }
}
