using System.Reflection;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Mensola.Core;

/// A record that puts itself right after it was read: numbers within their limits, nothing missing.
public interface IChecked<T> { T Checked(); }

/// Reads the app's records property by property. What cannot be read keeps its default, and entries of a list that
/// cannot be read are skipped, so one bad value never costs the rest of the file.
public sealed class Lenient : JsonConverterFactory
{
    public override bool CanConvert(Type t) => Attribute.IsDefined(t, typeof(LenientAttribute)) || IsList(t);
    static bool IsList(Type t) => t.IsGenericType && t.GetGenericTypeDefinition() == typeof(List<>);
    public override JsonConverter CreateConverter(Type t, JsonSerializerOptions o) =>
        (JsonConverter)Activator.CreateInstance(IsList(t) ? typeof(OfList<>).MakeGenericType(t.GetGenericArguments()[0]) : typeof(OfRecord<>).MakeGenericType(t))!;

    sealed class OfList<T> : JsonConverter<List<T>>
    {
        public override List<T> Read(ref Utf8JsonReader r, Type t, JsonSerializerOptions o)
        {
            using var d = JsonDocument.ParseValue(ref r); if (d.RootElement.ValueKind != JsonValueKind.Array) throw new JsonException();
            var l = new List<T>(); foreach (var e in d.RootElement.EnumerateArray()) try { if (e.Deserialize<T>(o) is { } v) l.Add(v); } catch (JsonException) { }
            return l;
        }
        public override void Write(Utf8JsonWriter w, List<T> l, JsonSerializerOptions o) { w.WriteStartArray(); foreach (var v in l) JsonSerializer.Serialize(w, v, o); w.WriteEndArray(); }
    }
    sealed class OfRecord<T> : JsonConverter<T> where T : class, new()
    {
        static readonly PropertyInfo[] all = typeof(T).GetProperties().Where(p => p.CanWrite).ToArray();
        static string Name(PropertyInfo p) => JsonNamingPolicy.CamelCase.ConvertName(p.Name);
        public override T Read(ref Utf8JsonReader r, Type t, JsonSerializerOptions o)
        {
            using var d = JsonDocument.ParseValue(ref r); if (d.RootElement.ValueKind != JsonValueKind.Object) throw new JsonException();
            var made = new T();
            foreach (var p in all)
            {
                bool needed = Attribute.IsDefined(p, typeof(JsonRequiredAttribute));
                if (d.RootElement.TryGetProperty(Name(p), out var e) && e.ValueKind != JsonValueKind.Null) try { p.SetValue(made, e.Deserialize(p.PropertyType, o)); continue; } catch (JsonException) when (!needed) { }
                if (needed) throw new JsonException($"{p.Name} is missing");
            }
            return made is IChecked<T> c ? c.Checked() : made;
        }
        public override void Write(Utf8JsonWriter w, T v, JsonSerializerOptions o)
        {
            w.WriteStartObject();
            foreach (var p in all) if (p.GetValue(v) is { } x) { w.WritePropertyName(Name(p)); JsonSerializer.Serialize(w, x, p.PropertyType, o); }
            w.WriteEndObject();
        }
    }
}
[AttributeUsage(AttributeTargets.Class)] public sealed class LenientAttribute : Attribute { }
