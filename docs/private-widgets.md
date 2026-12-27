# Private widgets

A private widget is a small dashboard of row counts from a Supabase project. It is not in the app's source. A **code line** holds its whole definition, and until you add the code there is no sign of the widget in Mensola.

**To use one:** paste the code in **Settings > Widgets > Private widgets**, add the widget, and sign in under **Settings > Supabase**.

## What a code can and cannot do

- It can only count rows, in the project you signed in to, with your own login. Row level security still decides what you see.
- It cannot run code, change data or contact another address.
- It is not encrypted. Anyone who has the code can read the table names in it, so share it like an internal document. It holds no key and no password.

## Make one

Write a definition:

```json
{
  "type": "shop",
  "name": "Shop",
  "about": "Orders at a glance",
  "symbol": "cart",
  "tone": 3,
  "groups": [
    { "title": "Orders", "rows": [
      { "label": "Open", "table": "orders", "filters": [["status", "eq.open"]] },
      { "label": "Open, late", "table": "orders", "filters": [["status", "eq.open"], ["due_at", "lt.{now}"]] },
      { "label": "New today", "table": "orders", "filters": [["created_at", "gte.{midnight}"]] },
      { "label": "New, last 7 days", "table": "orders", "filters": [["created_at", "gte.{now-7d}"]] }
    ] }
  ],
  "headlines": [
    { "key": "open", "label": "Open orders", "row": 0, "caption": "orders open", "alertRow": 1, "alertCaption": "late" },
    { "key": "today", "label": "New today", "row": 2, "caption": "new today" }
  ]
}
```

Then turn it into a code:

```sh
./scripts/widget-code.py shop.json
```

| Field | Meaning |
|---|---|
| `type` | A short name of your own: small letters, digits and dashes. Adding a new code with the same `type` replaces the old one. |
| `symbol` | An [SF Symbols](https://developer.apple.com/sf-symbols/) name |
| `tone` | Colour: 0 blue, 1 orange, 2 red, 3 green, 4 indigo, 5 grey |
| `filters` | A column and a [PostgREST filter](https://docs.postgrest.org/en/stable/references/api/tables_views.html#operators) |
| `headlines` | What the tile can show. `row` and `alertRow` count through all rows from 0. The alert is added when it is above zero: "12 orders open, 3 late". |

Times: `{now}`, `{midnight}`, and either one with an offset in days or hours, such as `{now-7d}` or `{midnight+12h}`.

Limits: 6 groups, 24 rows, 4 headlines.

The `private/` folder is ignored by git, so it is a good place for definitions you do not want to publish.
