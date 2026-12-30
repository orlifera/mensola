using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Interop;
using Microsoft.Win32;

namespace Mensola;

static class SettingsWindow
{
    static readonly (string Name, string Glyph)[] pages = [("Widgets", "\uECA5"), ("Look", "\uE790"), ("Position", "\uE90E"), ("GitHub", "\uF003"), ("Supabase", "\uE968"), ("About", "\uE946")];
    static Window? window; static ListBox? list; static readonly ScrollViewer view = new() { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }; static string? launcher;

    public static void EditLauncher(string id) { Show("Widgets"); launcher = id; Fill(); } // showing a page leaves the launcher
    public static void Show(string? page = null)
    {
        Shelf.CloseCards();
        if (window == null)
        {
            list = new ListBox { Width = 180, BorderThickness = new Thickness(0), Background = System.Windows.Media.Brushes.Transparent, Margin = new Thickness(8, 8, 0, 8) }.Named("Pages");
            foreach (var (n, g) in pages) list.Items.Add(new ListBoxItem { Tag = n, Content = Ui.Line(12, Ui.Glyph(g, 16), Ui.Text(n)), Padding = new Thickness(12, 8, 12, 8) }.Named(n));
            list.SelectionChanged += (_, _) => { launcher = null; Fill(); }; var d = new DockPanel(); DockPanel.SetDock(list, Dock.Left); d.Children.Add(list); d.Children.Add(view);
            window = new Window { Title = "Mensola settings", Width = 780, Height = 600, MinWidth = 660, MinHeight = 440, WindowStartupLocation = WindowStartupLocation.CenterScreen, FontFamily = Ui.Font, Content = d };
            using (var s = typeof(App).Assembly.GetManifestResourceStream("app.ico")!) window.Icon = System.Windows.Media.Imaging.BitmapFrame.Create(s, System.Windows.Media.Imaging.BitmapCreateOptions.None, System.Windows.Media.Imaging.BitmapCacheOption.OnLoad);
            window.Closed += (_, _) => { window = null; launcher = null; view.Content = null; (view.Parent as Panel)?.Children.Remove(view); }; list.SelectedIndex = 0;
        }
        if (page != null) list!.SelectedIndex = Array.FindIndex(pages, p => p.Name == page); window.Show(); if (window.WindowState == WindowState.Minimized) window.WindowState = WindowState.Normal; window.Activate(); Native.SetForegroundWindow(new WindowInteropHelper(window).Handle);
    }
    static void Fill() { if (list?.SelectedItem is not ListBoxItem { Tag: string n }) return; view.Content = Page(launcher != null ? "Launcher" : n); view.ScrollToTop(); }

    /// One page, also for pictures.
    public static FrameworkElement Page(string name)
    {
        UIElement?[] all = name switch { "Look" => LookPage(), "Position" => PositionPage(), "GitHub" => GitHubPage(), "Supabase" => SupabasePage(), "About" => AboutPage(), "Launcher" => LauncherPage(launcher ?? App.State.Profile.Widgets.First(w => w.Type == "launcher").Id), _ => WidgetsPage() };
        var title = Ui.Text(name, 24, bold: true); title.FontFamily = Bits.Display; var c = Bits.Column(18, all.Prepend(title).ToArray()); c.Margin = new Thickness(24, 16, 24, 24); c.MaxWidth = 640; return c;
    }
    /// A group of lines on a plate, with a line of explanation under it.
    static StackPanel Group(string? title, string? foot, params UIElement?[] lines)
    {
        var inside = new StackPanel(); foreach (var l in lines.OfType<UIElement>()) inside.Children.Add(new Border { Child = l, Padding = new Thickness(0, 7, 0, 7) });
        var b = new Border { Child = inside, CornerRadius = new CornerRadius(6), Padding = new Thickness(16, 7, 16, 7), BorderThickness = new Thickness(1) }; b.SetResourceReference(Border.BackgroundProperty, "CardBackgroundFillColorDefaultBrush"); b.SetResourceReference(Border.BorderBrushProperty, "CardStrokeColorDefaultBrush");
        return Bits.Column(7, title == null ? null : Ui.Text(title, 14, bold: true), b, foot == null ? null : Bits.Hint(foot));
    }
    static DockPanel Line(string label, params UIElement[] right) => Ui.Between(Ui.Text(label), right);
    static UIElement Labelled(string label, string note, UIElement right) { var words = Ui.Column(1, Ui.Text(label), Bits.Hint(note)); words.Margin = new Thickness(0, 0, 16, 0); return Ui.Between(words, right); }
    static void Set(Func<AppState, AppState> change) => App.Store.Update(change);

    static UIElement?[] WidgetsPage()
    {
        var over = new Canvas { IsHitTestVisible = false }; var rows = new StackPanel();
        var bar = new Live(() => $"{App.State.Active} {string.Join("|", Shelf.Drawn.Select(id => $"{id} {App.State.Widget(id)!.Look}"))}", () =>
        {
            rows.Children.Clear(); (over.Parent as Panel)?.Children.Clear(); if (Shelf.Drawn.Count == 0) return Bits.Hint("This bar is empty. Add something below.");
            foreach (var id in Shelf.Drawn)
            {
                var w = App.State.Widget(id)!; var i = Widgets.Info(w.Type)!; var grip = new Border { Background = System.Windows.Media.Brushes.Transparent, Cursor = System.Windows.Input.Cursors.SizeNS, Padding = new Thickness(2, 8, 10, 8), Child = Ui.Line(12, Ui.Glyph("\uE76F", 12), Ui.Glyph(i.Glyph, 16), Ui.Text(i.Name)) }; ((StackPanel)grip.Child).Children[0].Opacity = 0.5;
                var right = new List<UIElement>(); if (i.Edit) right.Add(Ui.Button("Edit apps…", () => EditLauncher(id))); if (!i.NoSize) { var size = Ui.Pick("Size of " + i.Name, Widgets.Sizes, w.Look, v => Set(s => s.Edit(id, x => x with { Size = v }))); size.MinWidth = 104; right.Add(size); }
                int n = Shelf.Drawn.IndexOf(id); var up = Bits.Small("\uE70E", $"Move {i.Name} earlier", () => Shelf.Step(id, -1)); up.Visibility = n > 0 ? Visibility.Visible : Visibility.Hidden; var down = Bits.Small("\uE70D", $"Move {i.Name} later", () => Shelf.Step(id, 1)); down.Visibility = n < Shelf.Drawn.Count - 1 ? Visibility.Visible : Visibility.Hidden; right.AddRange([up, down, Bits.Small("\uE711", $"Remove {i.Name}", () => Set(s => s.Remove(id)))]);
                var row = Ui.Between(grip, right.ToArray()); row.Tag = id; row.Margin = new Thickness(0, 1, 0, 1); rows.Children.Add(row); Reorder.On(grip, row, rows, over, () => true, () => true, (a, b, after) => Set(s => s.Arrange(a, b, after)));
            }
            var g = new Grid(); g.Children.Add(rows); g.Children.Add(over); return g;
        });
        var profile = new Live(() => string.Join("|", App.State.Profiles.Select(p => p.Id)) + App.State.Active, () =>
        {
            var p = App.State.Profile; bool sure = false; var (box, name) = Bits.Field("Name", "Name", p.Name); box.Width = 220; ComboBox? pick = null; name.TextChanged += (_, _) => { Set(s => s.WithProfile(p.Id, x => x with { Name = name.Text })); if (pick?.SelectedItem is ComboBoxItem c) c.Content = name.Text; };
            pick = Ui.Pick("Profile", App.State.Profiles.Select(x => (x.Id, x.Name)).ToList(), p.Id, id => Set(s => s with { Active = id })); pick.MinWidth = 220; Button? delete = null;
            delete = Ui.Button("Delete profile…", () => { if (sure) { Set(s => s.DeleteProfile(p.Id)); return; } sure = true; delete!.Content = $"Delete {App.State.Profile.Name} and its widgets?"; }); delete.LostFocus += (_, _) => { sure = false; delete.Content = "Delete profile…"; }; delete.IsEnabled = App.State.Profiles.Count > 1;
            return Ui.Column(12, Line("Profile", pick), Line("Name", box), Ui.Line(8, Ui.Button("New profile", () => Set(s => s.AddProfile("New profile"))), delete));
        });
        var add = new Live(() => string.Join("|", Widgets.All.Select(w => w.Type + w.Name)), () => Ui.Column(12, Widgets.All.Select(i => { var icon = Ui.Glyph(i.Glyph, 18); icon.Width = 32; var l = new DockPanel(); DockPanel.SetDock(icon, Dock.Left); l.Children.Add(icon); l.Children.Add(Ui.Column(1, Ui.Text(i.Name), Bits.Hint(i.About))); return (UIElement)Ui.Between(l, Ui.Button("Add", () => Set(s => s.Add(i.Type))).Named("Add " + i.Name)); }).ToArray()));
        var note = Bits.Hint(""); note.Visibility = Visibility.Collapsed; void Say(string s) { note.Text = s; note.Visibility = s == "" ? Visibility.Collapsed : Visibility.Visible; } PasswordBox? code = null;
        void Enter() { if (code!.Password == "") return; try { var w = PrivateWidgets.Add(code.Password); code.Password = ""; Say($"{w.Name} is in the list above."); } catch (Problem e) { Say(e.Message); } }
        var field = Bits.Password("Widget code", "mensola1.…", Enter, out code); var go = Ui.Button("Add", Enter).Named("Add widget code"); go.Margin = new Thickness(8, 0, 0, 0); var line = new DockPanel(); DockPanel.SetDock(go, Dock.Right); line.Children.Add(go); line.Children.Add(field);
        var mine = new Live(() => string.Join("|", PrivateWidgets.List.Select(w => w.Type + w.Name)), () => PrivateWidgets.List.Count == 0 ? null : Ui.Column(8, PrivateWidgets.List.Select(w => (UIElement)Line(w.Name, Ui.Button("Remove", () => { PrivateWidgets.Remove(w.Type); Say(""); }).Named("Remove " + w.Name))).ToArray()));
        return [Group(null, "Each profile is its own bar. Drag the rows below to rearrange it, or right-click the bar and choose Edit bar to drag the tiles themselves. Right-click a tile for its size.", profile), Group("On the bar", null, bar), Group("Add a widget", null, add), Group("Private widgets", "Someone who made a widget for you can share it as a code. It counts rows in your own Supabase project and can do nothing else.", Bits.Column(8, line, note, mine))];
    }

    static UIElement?[] LauncherPage(string id)
    {
        List<Shortcut> Items() => App.State.Widget(id) is { } w ? Shortcut.Read(w) : []; void Save(IEnumerable<Shortcut> l) => App.Set(id, "items", Shortcut.List(l)); var note = Bits.Hint(""); note.Visibility = Visibility.Collapsed; void Say(string s) { note.Text = s; note.Visibility = s == "" ? Visibility.Collapsed : Visibility.Visible; }
        void Add(IEnumerable<Shortcut> more) { var l = Items(); foreach (var x in more) if (l.All(y => y.Target != x.Target)) l.Add(x); Save(l); }
        void Icon(Shortcut x, string? name) { Save(Items().Select(y => y.Target == x.Target ? y with { Icon = name } : y)); LinkIcons.Remove(x.Icon); Say(""); }
        void Choose(Shortcut x) { var d = new OpenFileDialog { Title = $"Choose an icon for {x.Name}", Filter = "Pictures|*.png;*.jpg;*.jpeg;*.ico;*.gif;*.bmp" }; if (d.ShowDialog(window) != true) return; if (LinkIcons.Add(d.FileName) is { } n) Icon(x, n); else Say("That picture could not be used. Try a PNG or JPEG."); }
        var over = new Canvas { IsHitTestVisible = false }; var rows = new StackPanel();
        var list = new Live(() => string.Join("|", Items().Select(x => $"{x} {x.Kind != "url" && Apps.Icon(x.Target) != null}")), () =>
        {
            rows.Children.Clear(); (over.Parent as Panel)?.Children.Clear(); var all = Items(); if (all.Count == 0) return Bits.Hint("Nothing here yet. Add apps, folders, files or web links.");
            foreach (var x in all)
            {
                int n = all.IndexOf(x); void Swap(int to) { var l = Items(); (l[n], l[to]) = (l[to], l[n]); Save(l); }
                var grip = new Border { Background = System.Windows.Media.Brushes.Transparent, Cursor = System.Windows.Input.Cursors.SizeNS, Padding = new Thickness(2, 4, 10, 4), Child = Ui.Line(12, Ui.Glyph("\uE76F", 12), Bits.Icon(x, 26), Bits.Line(x.Name)) }; ((StackPanel)grip.Child).Children[0].Opacity = 0.5; var right = new List<UIElement>();
                if (x.Kind == "url") { if (x.Icon != null) right.Add(Bits.Small("\uE7A7", $"Use the letter for {x.Name}", () => Icon(x, null))); right.Add(Bits.Small("\uE91B", $"Change the icon of {x.Name}", () => Choose(x))); }
                var up = Bits.Small("\uE70E", $"Move {x.Name} earlier", () => Swap(n - 1)); up.Visibility = n > 0 ? Visibility.Visible : Visibility.Hidden; var down = Bits.Small("\uE70D", $"Move {x.Name} later", () => Swap(n + 1)); down.Visibility = n < all.Count - 1 ? Visibility.Visible : Visibility.Hidden; right.AddRange([up, down, Bits.Small("\uE711", $"Remove {x.Name}", () => { Save(Items().Where(y => y.Target != x.Target)); LinkIcons.Remove(x.Icon); })]);
                var row = Ui.Between(grip, right.ToArray()); row.Tag = x.Target; rows.Children.Add(row);
                Reorder.On(grip, row, rows, over, () => true, () => true, (a, b, after) => { var l = Items(); var m = l.First(y => y.Target == a); l.Remove(m); l.Insert(l.FindIndex(y => y.Target == b) + (after ? 1 : 0), m); Save(l); });
            }
            var g = new Grid(); g.Children.Add(rows); g.Children.Add(over); return g;
        });
        List<Shortcut>? installed = null; Live? hits = null; var (box, search) = Bits.Field("Find an app", "Type the name of an app"); search.TextChanged += (_, _) => hits!.Refresh();
        hits = new Live(() => $"{search.Text}|{installed != null}|{Items().Count}|{string.Join("", Found().Select(x => Apps.Icon(x.Target) != null))}", () => search.Text.Trim() == "" ? null : installed == null ? Bits.Hint("Reading the apps on this PC…") : Found() is { Count: > 0 } f ? Ui.Column(0, f.Select(x => (UIElement)Bits.Press(Ui.Line(10, Bits.Icon(x, 24), Bits.Line(x.Name)), "Add " + x.Name, () => { Add([x]); search.Text = ""; })).ToArray()) : Bits.Hint("No app by that name."));
        List<Shortcut> Found() => search.Text.Trim() is { Length: > 0 } t && installed != null ? installed.Where(x => x.Name.Contains(t, StringComparison.CurrentCultureIgnoreCase) && Items().All(y => y.Target != x.Target)).Take(6).ToList() : [];
        if (App.Frozen == null) App.Run(async () => { installed = await Apps.Installed(); hits.Refresh(); });
        Shortcut Of(string f) => new("path", f, Apps.Name(f));
        var files = Ui.Line(8, Ui.Button("Add files…", () => { var d = new OpenFileDialog { Title = "Add to the launcher", Multiselect = true }; if (d.ShowDialog(window) == true) Add(d.FileNames.Select(Of)); }), Ui.Button("Add a folder…", () => { var d = new OpenFolderDialog { Title = "Add to the launcher", Multiselect = true }; if (d.ShowDialog(window) == true) Add(d.FolderNames.Select(Of)); }));
        var link = Bits.OneField("Web link", "https://", "Add", v => { if (Shortcut.Link(v) is { } l) { Add([l]); Say(""); } else if (v != "") Say("That is not a web address."); }, clears: true); var back = Ui.Button("Done", () => { launcher = null; Fill(); }); back.HorizontalAlignment = HorizontalAlignment.Left;
        return [Group("On this launcher", null, list), Group("Add", null, Ui.Column(8, Ui.Text("App"), box, hits), files, link, note), back];
    }

    static UIElement?[] LookPage() => [Group(null, "System follows the light or dark setting of your PC. Vivid gives every tile its own colour.",
        Ui.Column(8, Ui.Text("Theme"), Bits.Segments(Look.Themes, App.State.Theme, v => Set(s => s with { Theme = v }))), Ui.Column(8, Ui.Text("Size"), Bits.Segments([(0.85, "Small"), (1.0, "Medium"), (1.2, "Large"), (1.4, "Extra large")], App.State.Size, v => Set(s => s with { Size = v }))))];

    static UIElement?[] PositionPage()
    {
        var displays = Display.All(); var names = new List<(string, string)> { ("primary", "Main display"), ("all", "Every display") }; names.AddRange(displays.Select((d, i) => (d.Id, $"Display {i + 1}, {d.Bounds.Width} x {d.Bounds.Height}"))); if (names.All(n => n.Item1 != App.State.Display)) names.Add((App.State.Display, "Disconnected display"));
        var reserve = Ui.Check("Keep other windows clear of the bar", App.State.Reserve, v => Set(s => s with { Reserve = v })); reserve.IsEnabled = !App.State.Autohide;
        return [Group(null, "The bar always leaves room for the taskbar.", Ui.Column(8, Ui.Text("Screen edge"), Bits.Segments([(Edge.Bottom, "Bottom"), (Edge.Top, "Top"), (Edge.Left, "Left"), (Edge.Right, "Right")], App.State.Edge, v => Set(s => s with { Edge = v }))),
                Ui.Column(8, Ui.Text("Along the edge"), Bits.Segments([(Align.Start, "Start"), (Align.Center, "Centre"), (Align.End, "End")], App.State.Align, v => Set(s => s with { Align = v }))), Line("Display", Ui.Pick("Display", names, App.State.Display, v => Set(s => s with { Display = v })))),
            Group("Room for the bar", "Windows then treats the bar like the taskbar: maximised windows stop next to it. A bar that slides away keeps no room.", reserve),
            Group(null, null, Ui.Check("Slide away until the pointer touches the edge", App.State.Autohide, v => { Set(s => s with { Autohide = v }); reserve.IsEnabled = !v; }), Ui.Check("Hide while a program is in full screen", App.State.FullscreenHide, v => Set(s => s with { FullscreenHide = v })), Ui.Check("Open when I sign in", Startup.On, v => Startup.On = v))];
    }

    static UIElement?[] GitHubPage() => [new Live(() => $"{Accounts.Git}", () =>
    {
        var s = Accounts.Git; if (s.SignedIn) return Group(null, s.Kept ? "The token is kept in the Credential Manager of Windows. To end its access completely, delete it on GitHub too." : "Windows refused to keep the token, so it lasts until you quit.", Line("Connected as", Ui.Text(s.Login, bold: true)), Bits.Plain("Disconnect", () => { Accounts.GitHub.SignOut(); Pulse.Raise(); }));
        var note = Ui.Text("", faint: true); PasswordBox? token = null; bool busy = false; void Go() { if (busy || token!.Password == "") return; busy = true; note.Text = "Connecting…"; App.Run(async () => { await Accounts.GitHub.SignIn(token.Password); busy = false; note.Text = ""; token.Password = ""; Pulse.Raise(); }, e => { busy = false; note.Text = e; }); }
        var field = Bits.Password("Token", "github_pat_…", Go, out token);
        return Ui.Column(18, Group(null, "The GitHub inbox needs a token. The GitHub repo widget works without one for public repos, and with one for your private repos too. Mensola only reads, and sends the token to api.github.com only.", Ui.Column(6, Ui.Text("Token"), field), Ui.Line(12, Bits.Strong("Connect", Go), note)),
            Group("Get a token", null, Labelled("Read-only token", "Give it read access to pull requests, issues, commit statuses and checks. Covers one account or organisation, without notifications.", Ui.Button("Create…", () => App.Open("https://github.com/settings/personal-access-tokens/new")).Named("Create a read-only token")),
                Labelled("Classic token", "Covers everything you can see, with notifications. GitHub also lets this kind write to your repos, so keep it safe.", Ui.Button("Create…", () => App.Open("https://github.com/settings/tokens/new?description=Mensola&scopes=repo,notifications")).Named("Create a classic token"))));
    })];

    static UIElement?[] SupabasePage() => [new Live(() => $"{Accounts.Supa}", () =>
    {
        var s = Accounts.Supa; if (s.SignedIn) return Group(null, s.Kept ? "The session is kept in the Credential Manager of Windows. Your password is not stored." : "Windows refused to keep the session, so it lasts until you quit. Your password is not stored.", Line("Signed in as", Ui.Text(s.Email, bold: true)), Line("Project", Ui.Text(s.Url.Replace("https://", ""), bold: true)), Bits.Plain("Sign out", () => App.Run(async () => { await Accounts.Supabase.SignOut(); Pulse.Raise(); })));
        var note = Ui.Text("", faint: true); PasswordBox? word = null; bool busy = false; var (a, url) = Bits.Field("Project address", "https://your-project.supabase.co", s.Url); var (b, key) = Bits.Field("Publishable key", "sb_publishable_…", s.Key); var (c, email) = Bits.Field("Email", "you@company.com", s.Email);
        void Go() { if (busy) return; busy = true; note.Text = "Signing in…"; App.Run(async () => { await Accounts.Supabase.SignIn(url.Text, key.Text, email.Text, word!.Password); busy = false; note.Text = ""; word.Password = ""; Pulse.Raise(); }, e => { busy = false; note.Text = e; }); }
        var d = Bits.Password("Password", "", Go, out word); return Group(null, "The Supabase widget reads your project with your own login, so it only shows what your account may see. The address and key are in the Supabase dashboard under Project Settings, API.", Ui.Column(5, Ui.Text("Project address"), a), Ui.Column(5, Ui.Text("Publishable key"), b), Ui.Column(5, Ui.Text("Email"), c), Ui.Column(5, Ui.Text("Password"), d), Ui.Line(12, Bits.Strong("Sign in", Go), note));
    })];

    static UIElement?[] AboutPage()
    {
        Button? copy = null; copy = Bits.Plain("Copy diagnostics", () => { if (App.Copy(Shelf.Report())) copy!.Content = "Copied"; });
        return [Group(null, null, Line("Mensola", Ui.Text(Host.Version, bold: true)), Ui.Text("Mensola is Italian for shelf. Press Ctrl+Alt+M anywhere to show or hide it, and right-click a tile to move or remove it.")),
            Group("Your data", null, Ui.Text("Everything is kept in one folder on this PC. There is no account and no tracking. Weather comes from Open-Meteo and exchange rates from Frankfurter. GitHub, Supabase, calendars and live numbers use the accounts and addresses you add. Each is only contacted while you use that widget."), Bits.Plain("Show in Explorer", () => Host.Reveal(Path.Combine(Host.DataFolder, "state.json")))),
            Group("If something misbehaves", "Copies a short technical report about the bar, your displays and full screen detection. It has none of your content.", copy)];
    }
}
