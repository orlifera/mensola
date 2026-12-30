using System;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Kit;
using Mensola.Core;

namespace Mensola;

// A probe of the runner, not the app yet.
static class Program
{
    [STAThread] static int Main() => Host.Run("Mensola", Start);
    static void Start()
    {
        if (Host.Env("SNAPSHOT") is { } path)
        {
            var p = new WrapPanel(); var codes = "E823 E917 E916 E121 EC92 E787 E8BF E8EF E70B E70F E8FD E9D5 E73A E73E E711 E710 E8B5 E8A5 E8B7 E838 EC4F E8D6 E768 E769 E892 E893 E950 EEA1 E9D9 E7F4 E713 E790 EF3C E77F E8C8 F0E3 E734 E735 ECAA E71D ECA5 F0E2 EB42 E945 E9CA E706 E708 E753 E946 E771 E7C4 E90C E90D E90E E943 EBE8 E8F1 EDA2 E8EC E8AB E9E9 E767 E74F E7E8 E722 E793 E7BA EC32 E759 E700 E70D E70E E76B E76C E8A7 E97A E7A7 E8B9 E91B E72E E719 E77B E716 E715 E8CB E95E E9F9 E9D2 EB05 E930 E73D E783 EA39 E8FB E9F5 E895 ECC5 ED5E F003 E8CE E8EE E8A1 E9CE E948 E94D E94E E94F E80A F168 F0B4 E1D3 E968 E7BE E81C E82D E774 E8F4 E9A1 E9A2 ED5C E7C3 EDE4 EC7A EA80 E799 E9F3 E9EC E950 F158 E784 E7C1 E8D4 EB9F E8E3 F19E F1AD E8A9 F738 F5B0 F5B1 F8AE F8AC F8AD E9AE E128 E1D2 EC26 EC24 E975 E7B7 E72A E898 E896 E8DE EE92 EE93 F413 F1D8 EB50 EB51 E00B E129 E9B2 E9B3 E9D3 E9E6 E9A9 E8F0 E90F E912 E74E E756 E8F2 E99A E734 ECCD F120 F140 F142".Split(' ').Distinct();
            foreach (var c in codes) p.Children.Add(new Border { Width = 58, Child = Ui.Column(2, Ui.Glyph(((char)Convert.ToInt32(c, 16)).ToString(), 24), Ui.Text(c, 11)) });
            Shot.Save(p, 1000, path); return;
        }
        var bar = new Glass("Mensola", false) { Content = new Border { Margin = new Thickness(6), Width = 200, HorizontalAlignment = HorizontalAlignment.Left, CornerRadius = new CornerRadius(8), Background = new SolidColorBrush(Color.FromArgb(180, 255, 255, 255)), Child = Ui.Text("Probe text", 25, true) } };
        var button = new Button { Content = Ui.Text("Inside a button") }; System.Windows.Automation.AutomationProperties.SetName(button, "Named button"); ((Border)bar.Content).Child = Ui.Column(4, Ui.Text("Probe text"), button);
        bar.Show(); var d = Display.All()[0]; var strip = new AppBar(bar.Handle); strip.Changed += () => Host.Log("appbar changed");
        var r = strip.Reserve(d.Bounds, Edge.Bottom, 94); Host.Log($"strip {r.Left} {r.Top} {r.Right} {r.Bottom}, glass {Theme.Glass}");
        bar.PlaceAt(new() { Left = 100, Right = 900, Top = r.Top + 8, Bottom = r.Bottom - 8 });
        if (Host.Env("BRIEF") != null) { strip.Release(); Host.Quit(); }
    }
}
