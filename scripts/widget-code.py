#!/usr/bin/env python3
"""Turns a private widget definition into a code for Settings > Widgets > Private widgets.

    ./scripts/widget-code.py my-widget.json

The format is described in docs/private-widgets.md. Keep the definition and the code out of a public repository
if the table names are nobody's business.
"""
import base64, json, sys, zlib

if len(sys.argv) != 2:
    sys.exit(__doc__)
with open(sys.argv[1], encoding="utf-8") as f:
    text = json.dumps(json.load(f), separators=(",", ":"), ensure_ascii=False).encode()
c = zlib.compressobj(9, zlib.DEFLATED, -15)
print("mensola1." + base64.urlsafe_b64encode(c.compress(text) + c.flush()).decode().rstrip("="))
