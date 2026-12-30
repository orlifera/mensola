using System.Globalization;

namespace Mensola.Core;

/// Small arithmetic parser: + - * / ^ % ( ) and decimals.
public sealed class Calculator
{
    readonly string s; int i;
    Calculator(string s) { this.s = s; }
    static Problem Bad => new("Check the sum");

    public static double Run(string text)
    {
        var t = string.Concat(text.Where(c => !char.IsWhiteSpace(c))).Replace('×', '*').Replace('x', '*').Replace('÷', '/').Replace('−', '-').Replace(',', '.');
        if (t.Length is 0 or > 500) throw Bad;
        var c = new Calculator(t); double v = c.Sum(); if (c.i != t.Length) throw Bad;
        if (!double.IsFinite(v)) throw new Problem("Not a number");
        return double.Parse(v.ToString("G12", CultureInfo.InvariantCulture), CultureInfo.InvariantCulture);
    }
    public static double? Try(string text) { try { return Run(text); } catch (Problem) { return null; } }

    char At => i < s.Length ? s[i] : '\0';
    bool Eat(char c) { if (At != c) return false; i++; return true; }
    string Digits() { int from = i; while (char.IsAsciiDigit(At)) i++; return s[from..i]; }
    double Number()
    {
        var t = Digits(); if (Eat('.')) { var f = Digits(); if (t.Length + f.Length == 0) throw Bad; t = $"{(t == "" ? "0" : t)}.{(f == "" ? "0" : f)}"; }
        if (t == "") throw Bad;
        if (At is 'e' or 'E') { int back = i++; var sign = Eat('-') ? "-" : ""; if (sign == "") Eat('+'); var e = Digits(); if (e == "") i = back; else t += "e" + sign + e; }
        return double.Parse(t, CultureInfo.InvariantCulture);
    }
    double Atom() { double v; if (Eat('(')) { v = Sum(); if (!Eat(')')) throw Bad; } else v = Number(); while (Eat('%')) v /= 100; return v; }
    double Power() { double b = Atom(); return Eat('^') ? Math.Pow(b, Unary()) : b; }
    double Unary() => Eat('-') ? -Unary() : Eat('+') ? Unary() : Power();
    double Product() { double v = Unary(); while (true) if (Eat('*')) v *= Unary(); else if (Eat('/')) v /= Unary(); else return v; }
    double Sum() { double v = Product(); while (true) if (Eat('+')) v += Product(); else if (Eat('-')) v -= Product(); else return v; }
}

public static class Units
{
    public static readonly (string Name, (string Name, double Size)[] Units)[] Groups =
    [
        ("Length", [("m", 1), ("km", 1000), ("cm", 0.01), ("mm", 0.001), ("in", 0.0254), ("ft", 0.3048), ("yd", 0.9144), ("mi", 1609.344)]),
        ("Weight", [("kg", 1), ("g", 0.001), ("lb", 0.45359237), ("oz", 0.028349523125), ("t", 1000)]),
        ("Volume", [("l", 1), ("ml", 0.001), ("US gal", 3.785411784), ("US cup", 0.2365882365), ("US fl oz", 0.0295735295625)]),
        ("Data", [("MB", 1), ("KB", 0.001), ("GB", 1000), ("TB", 1e6), ("MiB", 1.048576), ("GiB", 1073.741824)]),
        ("Temperature", [("°C", 1), ("°F", 1), ("K", 1)]),
    ];
    public static string[] Names(string group) => Groups.FirstOrDefault(g => g.Name == group).Units?.Select(u => u.Name).ToArray() ?? [];
    public static double? Convert(string group, double v, string a, string b)
    {
        var u = Groups.FirstOrDefault(g => g.Name == group).Units ?? []; var x = u.FirstOrDefault(n => n.Name == a); var y = u.FirstOrDefault(n => n.Name == b); if (x.Name == null || y.Name == null) return null;
        if (group != "Temperature") return v * x.Size / y.Size;
        double c = a == "°F" ? (v - 32) / 1.8 : a == "K" ? v - 273.15 : v; return b == "°F" ? c * 1.8 + 32 : b == "K" ? c + 273.15 : c;
    }
}
