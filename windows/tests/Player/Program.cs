using Windows.Media;
using Windows.Media.Control;
using Windows.Media.Playback;
using Windows.Storage;
using Windows.Storage.Streams;

// Player <picture> <log file>: "plays" one song until it is stopped. Player read: lists what Windows says is playing.
if (args[0] == "read")
{
    var m = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
    foreach (var s in m.GetSessions()) { var i = await s.TryGetMediaPropertiesAsync(); Console.WriteLine($"{s.SourceAppUserModelId} | {i.Title} | {i.Artist} | {s.GetPlaybackInfo().PlaybackStatus} | {i.Thumbnail != null}"); }
    Console.WriteLine($"current: {m.GetCurrentSession()?.SourceAppUserModelId}"); return;
}
void Log(string line) => File.AppendAllText(args[1], line + "\n");
var player = new MediaPlayer(); player.CommandManager.IsEnabled = false; // the buttons are ours
var c = player.SystemMediaTransportControls; c.IsEnabled = c.IsPlayEnabled = c.IsPauseEnabled = c.IsNextEnabled = c.IsPreviousEnabled = true;
var titles = new[] { "Low Tide", "Second Wind" }; int at = 0;
async Task Show()
{
    var u = c.DisplayUpdater; u.Type = MediaPlaybackType.Music; u.MusicProperties.Title = titles[at]; u.MusicProperties.Artist = "The Harbour Lights";
    u.Thumbnail = RandomAccessStreamReference.CreateFromFile(await StorageFile.GetFileFromPathAsync(args[0])); u.Update();
}
c.ButtonPressed += async (_, e) =>
{
    Log(e.Button.ToString());
    if (e.Button == SystemMediaTransportControlsButton.Pause) c.PlaybackStatus = MediaPlaybackStatus.Paused;
    if (e.Button == SystemMediaTransportControlsButton.Play) c.PlaybackStatus = MediaPlaybackStatus.Playing;
    if (e.Button is SystemMediaTransportControlsButton.Next or SystemMediaTransportControlsButton.Previous) { at = 1 - at; await Show(); }
};
c.PlaybackStatus = MediaPlaybackStatus.Playing; await Show(); Log("started"); await Task.Delay(-1);
