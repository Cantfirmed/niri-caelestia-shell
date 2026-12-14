#!/usr/bin/env python3
"""Build tutorial data from the user's live Niri config and XKB keymap.

Outputs JSON containing:
  * the configured keyboard layout/variant and rendered transparent-keyboard keys
  * all binds parsed from config.kdl (following include "..." recursively)
  * a dynamic lesson list whose accepted chords come from the configured binds

The shell's tutorial overlay runs this on every open, so rebinding Niri or
changing the XKB layout is reflected without restarting the shell.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

# ---------------------------------------------------------------------------
# KDL subset parser (enough for Niri's config: nodes, args, props, children)
# ---------------------------------------------------------------------------


@dataclass
class Token:
    kind: str
    value: object
    line: int


@dataclass
class Node:
    name: str
    args: list = field(default_factory=list)
    props: dict = field(default_factory=dict)
    children: list = field(default_factory=list)
    line: int = 0


def _unescape(raw: str) -> str:
    out = []
    i = 0
    while i < len(raw):
        c = raw[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        i += 1
        if i >= len(raw):
            break
        e = raw[i]
        i += 1
        mapping = {
            "n": "\n",
            "t": "\t",
            "r": "\r",
            '\\"': '"',
            "\\": "\\",
            "b": "\b",
            "f": "\f",
        }
        if e in mapping:
            out.append(mapping[e])
        elif e == "u" and i + 4 <= len(raw):
            try:
                out.append(chr(int(raw[i : i + 4], 16)))
                i += 4
            except ValueError:
                out.append("u")
        else:
            out.append(e)
    return "".join(out)


def tokenize(text: str) -> list[Token]:
    tokens: list[Token] = []
    i = 0
    line = 1
    n = len(text)
    while i < n:
        c = text[i]
        if c in " \t\r":
            i += 1
            continue
        if c == "\n":
            tokens.append(Token("newline", "\n", line))
            line += 1
            i += 1
            continue
        if c == "\\" and i + 1 < n and text[i + 1] == "\n":
            line += 1
            i += 2
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            depth = 1
            while i < n and depth:
                if text[i] == "/" and i + 1 < n and text[i + 1] == "*":
                    depth += 1
                    i += 2
                elif text[i] == "*" and i + 1 < n and text[i + 1] == "/":
                    depth -= 1
                    i += 2
                else:
                    if text[i] == "\n":
                        line += 1
                    i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "-":
            tokens.append(Token("slashdash", "/-", line))
            i += 2
            continue
        if c in "{};=":
            tokens.append(Token(c, c, line))
            i += 1
            continue
        if c == '"':
            i += 1
            buf = []
            while i < n and text[i] != '"':
                if text[i] == "\\" and i + 1 < n:
                    buf.append(text[i])
                    buf.append(text[i + 1])
                    if text[i + 1] == "\n":
                        line += 1
                    i += 2
                else:
                    if text[i] == "\n":
                        line += 1
                    buf.append(text[i])
                    i += 1
            i += 1
            tokens.append(Token("string", _unescape("".join(buf)), line))
            continue
        # Raw strings: r"..." / r#"..."#
        if c == "r" and i + 1 < n and text[i + 1] in ('"', "#"):
            j = i + 1
            hashes = 0
            while j < n and text[j] == "#":
                hashes += 1
                j += 1
            if j < n and text[j] == '"':
                j += 1
                end_marker = '"' + "#" * hashes
                end = text.find(end_marker, j)
                if end == -1:
                    end = n
                raw = text[j:end]
                line += raw.count("\n")
                tokens.append(Token("string", raw, line))
                i = end + len(end_marker)
                continue
        st = i
        while i < n and text[i] not in " \t\r\n{};=\"":
            if text[i] == "/" and i + 1 < n and text[i + 1] in "/*-":
                break
            i += 1
        if i == st:
            i += 1
            continue
        word = text[st:i]
        if word == "true":
            tokens.append(Token("literal", True, line))
        elif word == "false":
            tokens.append(Token("literal", False, line))
        elif word == "null":
            tokens.append(Token("literal", None, line))
        elif re.fullmatch(r"[+-]?\d+", word):
            tokens.append(Token("number", int(word), line))
        elif re.fullmatch(r"[+-]?\d+\.\d+", word):
            tokens.append(Token("number", float(word), line))
        else:
            tokens.append(Token("ident", word, line))
    return tokens


class KLDParser:
    def __init__(self, tokens: list[Token]):
        self.tokens = tokens
        self.pos = 0

    def peek(self, offset: int = 0) -> Token | None:
        p = self.pos + offset
        return self.tokens[p] if p < len(self.tokens) else None

    def consume(self) -> Token | None:
        t = self.peek()
        if t is not None:
            self.pos += 1
        return t

    def skip_trivia(self) -> None:
        while True:
            t = self.peek()
            if t is None:
                return
            if t.kind in ("newline", ";"):
                self.pos += 1
            else:
                return

    def parse_nodes(self, stop_at_rbrace: bool = False) -> list[Node]:
        nodes: list[Node] = []
        while True:
            self.skip_trivia()
            t = self.peek()
            if t is None:
                break
            if t.kind == "}":
                if stop_at_rbrace:
                    break
                self.consume()
                continue
            try:
                nodes.append(self.parse_node())
            except Exception:
                # Skip a malformed node to keep the rest usable.
                while self.peek() is not None and self.peek().kind not in ("newline", ";", "}"):
                    self.consume()
        return nodes

    def parse_node(self) -> Node:
        start = self.consume()
        if start is None:
            raise ValueError("unexpected EOF")
        name = str(start.value)
        node = Node(name=name, line=start.line)
        while True:
            t = self.peek()
            if t is None:
                break
            if t.kind in ("newline", ";"):
                self.consume()
                break
            if t.kind == "}":
                break
            if t.kind == "slashdash":
                self.consume()
                nxt = self.peek()
                if nxt and nxt.kind == "{":
                    self.consume()
                    self.parse_nodes(True)
                    self._consume_rbrace()
                elif nxt:
                    self.consume()
                    nxt2 = self.peek()
                    if nxt2 and nxt2.kind == "=":
                        self.consume()
                        if self.peek():
                            self.consume()
                continue
            if t.kind == "{":
                self.consume()
                node.children = self.parse_nodes(True)
                self._consume_rbrace()
                # Optional semicolon after a block.
                if self.peek() and self.peek().kind == ";":
                    self.consume()
                break
            # Property key=value
            if t.kind in ("ident", "string") and self.peek(1) and self.peek(1).kind == "=":
                key = str(t.value)
                self.consume()
                self.consume()
                val_tok = self.consume()
                node.props[key] = val_tok.value if val_tok else None
                continue
            if t.kind in ("ident", "string", "number", "literal"):
                self.consume()
                node.args.append(t.value)
            else:
                self.consume()
        return node

    def _consume_rbrace(self) -> None:
        if self.peek() and self.peek().kind == "}":
            self.consume()


# ---------------------------------------------------------------------------
# Parse config files
# ---------------------------------------------------------------------------


def parse_kdl_file(path: Path) -> tuple[list[Node], str | None]:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as e:
        return [], f"cannot read {path}: {e}"
    try:
        return KLDParser(tokenize(text)).parse_nodes(), None
    except Exception as e:  # pragma: no cover - defensive
        return [], f"cannot parse {path}: {e}"


def resolve_include(base_file: Path, raw: str) -> Path:
    p = str(raw)
    if p.startswith("~"):
        p = os.path.expanduser(p)
    inc = Path(p)
    if not inc.is_absolute():
        inc = base_file.parent / inc
    return inc


def load_config_tree(root_path: Path) -> tuple[list[tuple[Node, Path]], list[str]]:
    """Return top-level (node, source_path) in include order plus warnings."""
    result: list[tuple[Node, Path]] = []
    warnings: list[str] = []
    stack: list[Path] = []

    def visit(path: Path) -> None:
        resolved = path.expanduser()
        try:
            resolved = resolved.resolve()
        except OSError:
            pass
        if resolved in stack:
            warnings.append(f"include cycle skipped: {resolved}")
            return
        if not resolved.exists():
            warnings.append(f"config file not found: {resolved}")
            return
        stack.append(resolved)
        nodes, err = parse_kdl_file(resolved)
        if err:
            warnings.append(err)
        for node in nodes:
            if node.name == "include" and node.args:
                inc = resolve_include(resolved, str(node.args[0]))
                visit(inc)
            else:
                result.append((node, resolved))
        stack.pop()

    visit(root_path)
    return result, warnings


# ---------------------------------------------------------------------------
# Keymap parsing
# ---------------------------------------------------------------------------

ASCII_GLYPHS = {
    "space": " ",
    "exclam": "!",
    "quotedbl": '"',
    "numbersign": "#",
    "dollar": "$",
    "percent": "%",
    "ampersand": "&",
    "apostrophe": "'",
    "parenleft": "(",
    "parenright": ")",
    "asterisk": "*",
    "plus": "+",
    "comma": ",",
    "minus": "-",
    "period": ".",
    "slash": "/",
    "colon": ":",
    "semicolon": ";",
    "less": "<",
    "equal": "=",
    "greater": ">",
    "question": "?",
    "at": "@",
    "bracketleft": "[",
    "backslash": "\\",
    "bracketright": "]",
    "asciicircum": "^",
    "underscore": "_",
    "grave": "`",
    "braceleft": "{",
    "bar": "|",
    "braceright": "}",
    "asciitilde": "~",
    "quoteleft": "`",
    "quoteright": "'",
    "quotedblleft": '"',
    "quotedblright": '"',
    "endash": "–",
    "emdash": "—",
    "bullet": "•",
    "ellipsis": "…",
}

LATIN_GLYPHS = {
    "agrave": "à",
    "aacute": "á",
    "acircumflex": "â",
    "atilde": "ã",
    "adiaeresis": "ä",
    "aring": "å",
    "ae": "æ",
    "ccedilla": "ç",
    "egrave": "è",
    "eacute": "é",
    "ecircumflex": "ê",
    "ediaeresis": "ë",
    "igrave": "ì",
    "iacute": "í",
    "icircumflex": "î",
    "idiaeresis": "ï",
    "eth": "ð",
    "ntilde": "ñ",
    "ograve": "ò",
    "oacute": "ó",
    "ocircumflex": "ô",
    "otilde": "õ",
    "odiaeresis": "ö",
    "oslash": "ø",
    "oe": "œ",
    "ssharp": "ß",
    "thorn": "þ",
    "ugrave": "ù",
    "uacute": "ú",
    "ucircumflex": "û",
    "udiaeresis": "ü",
    "yacute": "ý",
    "ydiaeresis": "ÿ",
    "mu": "µ",
    "onequarter": "¼",
    "onehalf": "½",
    "threequarters": "¾",
    "onesuperior": "¹",
    "twosuperior": "²",
    "threesuperior": "³",
    "exclamdown": "¡",
    "questiondown": "¿",
    "guillemotleft": "«",
    "guillemotright": "»",
    "leftdoublequotemark": "“",
    "rightdoublequotemark": "”",
    "leftsinglequotemark": "‘",
    "rightsinglequotemark": "’",
    "yen": "¥",
    "brokenbar": "¦",
    "notsign": "¬",
    "multiply": "×",
    "division": "÷",
    "plusminus": "±",
    "paragraph": "¶",
    "degree": "°",
    "periodcentered": "·",
    "masculine": "º",
    "feminine": "ª",
    "cent": "¢",
    "sterling": "£",
    "currency": "¤",
    "section": "§",
    "copyright": "©",
    "registered": "®",
    "trademark": "™",
    "EuroSign": "€",
    "dead_grave": "`",
    "dead_acute": "´",
    "dead_circumflex": "^",
    "dead_tilde": "~",
    "dead_diaeresis": "¨",
    "dead_cedilla": "¸",
    "dead_belowdot": ".",
    "dead_hook": "?",
    "dead_stroke": "/",
    "dead_abovedot": ".",
    "dead_caron": "ˇ",
    "dead_breve": "˘",
    "dead_ogonek": "˛",
    "dead_macron": "¯",
    "dead_doubleacute": "˝",
    "dead_abovering": "˚",
    "dead_horn": "̛",
    "dead_currency": "¤",
    "dead_greek": "µ",
}

SPECIAL_KEYSYMS = {
    "Escape": "Esc",
    "Tab": "Tab",
    "ISO_Left_Tab": "Tab",
    "BackSpace": "Bksp",
    "Return": "Enter",
    "Enter": "Enter",
    "Insert": "Ins",
    "Delete": "Del",
    "Print": "PrtSc",
    "Sys_Req": "SysRq",
    "Home": "Home",
    "End": "End",
    "Left": "←",
    "Up": "↑",
    "Right": "→",
    "Down": "↓",
    "Prior": "PgUp",
    "Next": "PgDn",
    "Control_L": "Ctrl",
    "Control_R": "Ctrl",
    "Shift_L": "Shift",
    "Shift_R": "Shift",
    "Alt_L": "Alt",
    "Alt_R": "Alt",
    "Super_L": "Super",
    "Super_R": "Super",
    "Meta_L": "Meta",
    "Meta_R": "Meta",
    "ISO_Level3_Shift": "AltGr",
    "Caps_Lock": "Caps",
    "Num_Lock": "Num",
    "Scroll_Lock": "ScrLk",
    "Menu": "Menu",
    "Pause": "Pause",
    "Cancel": "Cancel",
    "Clear": "Clear",
    "NoSymbol": "",
    "space": "Space",
}

for _i in range(1, 13):
    SPECIAL_KEYSYMS[f"F{_i}"] = f"F{_i}"

QT_NAMED_KEYS = {
    "Escape": 0x01000000,
    "Tab": 0x01000001,
    "ISO_Left_Tab": 0x01000002,
    "Backtab": 0x01000002,
    "BackSpace": 0x01000003,
    "Return": 0x01000004,
    "Enter": 0x01000005,
    "Insert": 0x01000006,
    "Delete": 0x01000007,
    "Print": 0x01000009,
    "Sys_Req": 0x0100000A,
    "Home": 0x01000010,
    "End": 0x01000011,
    "Left": 0x01000012,
    "Up": 0x01000013,
    "Right": 0x01000014,
    "Down": 0x01000015,
    "Prior": 0x01000016,
    "Page_Up": 0x01000016,
    "Next": 0x01000017,
    "Page_Down": 0x01000017,
    "Shift_L": 0x01000020,
    "Shift_R": 0x01000020,
    "Control_L": 0x01000021,
    "Control_R": 0x01000021,
    "Meta_L": 0x01000022,
    "Meta_R": 0x01000022,
    "Alt_L": 0x01000023,
    "Alt_R": 0x01000023,
    "Caps_Lock": 0x01000024,
    "Num_Lock": 0x01000025,
    "Scroll_Lock": 0x01000026,
    "Menu": 0x01000035,
    "Help": 0x01000037,
    "Pause": 0x01000039,
    "Clear": 0x0100000B,
    "Cancel": 0x0100000C,
    "space": 0x20,
}
for _i in range(1, 13):
    QT_NAMED_KEYS[f"F{_i}"] = 0x0100002F + _i

QT_NAMED_LOWER = {k.lower(): v for k, v in QT_NAMED_KEYS.items()}

# Standard ANSI 75% physical key layout. Each tuple is (xkb key id, width).
MAIN_ROWS = [
    [("ESC", 1), ("FK01", 1), ("FK02", 1), ("FK03", 1), ("FK04", 1), ("FK05", 1), ("FK06", 1),
     ("FK07", 1), ("FK08", 1), ("FK09", 1), ("FK10", 1), ("FK11", 1), ("FK12", 1), ("PRSC", 1), ("DELE", 1)],
    [("TLDE", 1), ("AE01", 1), ("AE02", 1), ("AE03", 1), ("AE04", 1), ("AE05", 1), ("AE06", 1),
     ("AE07", 1), ("AE08", 1), ("AE09", 1), ("AE10", 1), ("AE11", 1), ("AE12", 1), ("BKSP", 2)],
    [("TAB", 1.5), ("AD01", 1), ("AD02", 1), ("AD03", 1), ("AD04", 1), ("AD05", 1), ("AD06", 1),
     ("AD07", 1), ("AD08", 1), ("AD09", 1), ("AD10", 1), ("AD11", 1), ("AD12", 1), ("BKSL", 1.5)],
    [("CAPS", 1.75), ("AC01", 1), ("AC02", 1), ("AC03", 1), ("AC04", 1), ("AC05", 1), ("AC06", 1),
     ("AC07", 1), ("AC08", 1), ("AC09", 1), ("AC10", 1), ("AC11", 1), ("RTRN", 2.25)],
    [("LFSH", 2.25), ("AB01", 1), ("AB02", 1), ("AB03", 1), ("AB04", 1), ("AB05", 1), ("AB06", 1),
     ("AB07", 1), ("AB08", 1), ("AB09", 1), ("AB10", 1), ("RTSH", 2.75)],
    [("LCTL", 1.25), ("LWIN", 1.25), ("LALT", 1.25), ("SPCE", 6.25), ("RALT", 1.25),
     ("RWIN", 1.25), ("COMP", 1.25), ("RCTL", 1.25)],
]

SPECIAL_KEY_LABELS = {
    "ESC": "Esc",
    "PRSC": "PrtSc",
    "DELE": "Del",
    "BKSP": "Bksp",
    "TAB": "Tab",
    "CAPS": "Caps",
    "RTRN": "Enter",
    "LFSH": "Shift",
    "RTSH": "Shift",
    "LCTL": "Ctrl",
    "RCTL": "Ctrl",
    "LWIN": "Super",
    "RWIN": "Super",
    "LALT": "Alt",
    "RALT": "AltGr",
    "COMP": "Menu",
    "SPCE": "Space",
    "LEFT": "←",
    "DOWN": "↓",
    "UP": "↑",
    "RGHT": "→",
}
for _i in range(1, 13):
    SPECIAL_KEY_LABELS[f"FK{_i:02d}"] = f"F{_i}"

FALLBACK_US_SYMBOLS = {
    "ESC": ["Escape"], "PRSC": ["Print", "Sys_Req"], "DELE": ["Delete"],
    "TLDE": ["grave", "asciitilde"],
    "AE01": ["1", "exclam"], "AE02": ["2", "at"], "AE03": ["3", "numbersign"],
    "AE04": ["4", "dollar"], "AE05": ["5", "percent"], "AE06": ["6", "asciicircum"],
    "AE07": ["7", "ampersand"], "AE08": ["8", "asterisk"], "AE09": ["9", "parenleft"],
    "AE10": ["0", "parenright"], "AE11": ["minus", "underscore"], "AE12": ["equal", "plus"],
    "BKSP": ["BackSpace", "BackSpace"], "TAB": ["Tab", "ISO_Left_Tab"],
    "AD01": ["q", "Q"], "AD02": ["w", "W"], "AD03": ["e", "E"], "AD04": ["r", "R"],
    "AD05": ["t", "T"], "AD06": ["y", "Y"], "AD07": ["u", "U"], "AD08": ["i", "I"],
    "AD09": ["o", "O"], "AD10": ["p", "P"], "AD11": ["bracketleft", "braceleft"],
    "AD12": ["bracketright", "braceright"], "BKSL": ["backslash", "bar"],
    "CAPS": ["Caps_Lock"], "AC01": ["a", "A"], "AC02": ["s", "S"], "AC03": ["d", "D"],
    "AC04": ["f", "F"], "AC05": ["g", "G"], "AC06": ["h", "H"], "AC07": ["j", "J"],
    "AC08": ["k", "K"], "AC09": ["l", "L"], "AC10": ["semicolon", "colon"],
    "AC11": ["apostrophe", "quotedbl"], "RTRN": ["Return"], "LFSH": ["Shift_L"],
    "AB01": ["z", "Z"], "AB02": ["x", "X"], "AB03": ["c", "C"], "AB04": ["v", "V"],
    "AB05": ["b", "B"], "AB06": ["n", "N"], "AB07": ["m", "M"], "AB08": ["comma", "less"],
    "AB09": ["period", "greater"], "AB10": ["slash", "question"], "RTSH": ["Shift_R"],
    "LCTL": ["Control_L"], "LWIN": ["Super_L"], "LALT": ["Alt_L"], "SPCE": ["space"],
    "RALT": ["ISO_Level3_Shift"], "RWIN": ["Super_R"], "COMP": ["Menu"], "RCTL": ["Control_R"],
    "LEFT": ["Left"], "DOWN": ["Down"], "UP": ["Up"], "RGHT": ["Right"],
}
for _i in range(1, 13):
    FALLBACK_US_SYMBOLS[f"FK{_i:02d}"] = [f"F{_i}"]


def keysym_to_glyph(sym: str) -> str:
    if not sym:
        return ""
    if sym in SPECIAL_KEYSYMS:
        return SPECIAL_KEYSYMS[sym]
    if sym in LATIN_GLYPHS:
        return LATIN_GLYPHS[sym]
    low = sym.lower()
    if low in ASCII_GLYPHS:
        return ASCII_GLYPHS[low]
    if low in LATIN_GLYPHS:
        glyph = LATIN_GLYPHS[low]
        if sym[:1].isupper() and glyph:
            return glyph.upper()
        return glyph
    if len(sym) == 1:
        return sym
    # Common Latin keysym forms uppercase first letter (e.g. Adiaeresis -> Ä).
    if len(sym) > 1 and sym[0].isupper() and sym[1:].islower() and sym.lower() in LATIN_GLYPHS:
        return LATIN_GLYPHS[sym.lower()].upper()
    if low.startswith("xf86"):
        return "Fn"
    if low.startswith("dead_"):
        return ""
    return ""


def keysym_to_qt(sym: str) -> int | None:
    if not sym:
        return None
    low = sym.lower()
    if sym in QT_NAMED_KEYS:
        return QT_NAMED_KEYS[sym]
    if low in QT_NAMED_LOWER:
        return QT_NAMED_LOWER[low]
    if low in ASCII_GLYPHS:
        ch = ASCII_GLYPHS[low]
        if len(ch) == 1:
            return ord(ch.upper()) if ch.isalpha() else ord(ch)
    if len(sym) == 1:
        return ord(sym.upper()) if sym.isalpha() else ord(sym)
    if sym.isalpha() and len(sym) == 1:
        return ord(sym.upper())
    return None


def compile_keymap(layout: str, variant: str, options: str, warnings: list[str]) -> dict[str, list[str]]:
    """Return {xkb_key_name: [keysyms...]} from xkbcli, falling back to US."""
    exe = shutil.which("xkbcli")
    if not exe:
        for candidate in (
            "/usr/bin/xkbcli",
            "/usr/local/bin/xkbcli",
            os.path.expanduser("~/anaconda3/bin/xkbcli"),
            os.path.expanduser("~/miniconda3/bin/xkbcli"),
        ):
            if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
                exe = candidate
                break
    if not exe:
        warnings.append("xkbcli not found; using US key labels")
        return {}
    cmd = [exe, "compile-keymap", "--layout", layout or "us"]
    if variant:
        cmd += ["--variant", variant]
    if options:
        cmd += ["--options", options]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=4)
        if proc.returncode != 0:
            warnings.append(f"xkbcli failed ({proc.returncode}); using fallback key labels")
            return {}
        text = proc.stdout
    except Exception as e:
        warnings.append(f"xkbcli error: {e}; using fallback key labels")
        return {}

    symbols: dict[str, list[str]] = {}
    for m in re.finditer(r"key\s+<([^>]+)>\s*\{(.*?)\}\s*;", text, re.S):
        key_id, body = m.group(1), m.group(2)
        group = re.search(r"symbols\[1\]\s*=\s*\[([^\]]*)\]", body)
        if not group:
            group = re.search(r"\[([^\]]*)\]", body)
        if not group:
            continue
        syms = [s.strip() for s in group.group(1).split(",") if s.strip()]
        if syms:
            symbols[key_id] = syms
    return symbols


# ---------------------------------------------------------------------------
# Chord + lesson handling
# ---------------------------------------------------------------------------

MOD_ALIASES = {
    "mod": "meta",
    "super": "meta",
    "logo": "meta",
    "meta": "meta",
    "win": "meta",
    "cmd": "meta",
    "ctrl": "ctrl",
    "control": "ctrl",
    "shift": "shift",
    "alt": "alt",
    "altgr": "altgr",
    "iso_level3_shift": "altgr",
}
MOD_DISPLAY = {"meta": "Super", "ctrl": "Ctrl", "alt": "Alt", "shift": "Shift", "altgr": "AltGr"}
MOD_QT_BITS = {"shift": 0x02000000, "ctrl": 0x04000000, "alt": 0x08000000, "meta": 0x10000000}
MOD_KEY_IDS = {"meta": "LWIN", "ctrl": "LCTL", "alt": "LALT", "shift": "LFSH"}

# Extra aliases for Niri key names that don't match keysym names directly.
KEY_TOKEN_ALIASES = {
    "escape": "escape",
    "esc": "escape",
    "return": "return",
    "enter": "return",
    "space": "space",
    "tab": "tab",
    "backspace": "backspace",
    "print": "print",
    "delete": "delete",
    "insert": "insert",
    "home": "home",
    "end": "end",
    "left": "left",
    "right": "right",
    "up": "up",
    "down": "down",
    "page_up": "prior",
    "pageup": "prior",
    "page_down": "next",
    "pagedown": "next",
    "menu": "menu",
    "capslock": "caps_lock",
    "minus": "minus",
    "equal": "equal",
    "bracketleft": "bracketleft",
    "bracketright": "bracketright",
    "slash": "slash",
    "period": "period",
    "comma": "comma",
    "semicolon": "semicolon",
    "apostrophe": "apostrophe",
    "grave": "grave",
    "backtick": "grave",
    "quoteleft": "grave",
    "backslash": "backslash",
}


@dataclass
class Binding:
    chord_raw: str
    action: str
    args: list
    title: str | None
    source: Path
    line: int
    order: int

    @property
    def arg_text(self) -> str:
        return " ".join(str(a) for a in self.args)


def record_binding(node: Node, source: Path, order: int) -> Binding | None:
    if not node.children:
        return None
    action_node = node.children[0]
    action = action_node.name
    args = list(action_node.args)
    title = node.props.get("hotkey-overlay-title")
    if title is not None and not isinstance(title, str):
        title = str(title)
    return Binding(
        chord_raw=node.name,
        action=action,
        args=args,
        title=title,
        source=source,
        line=node.line,
        order=order,
    )


def parse_chord(raw: str, symbols: dict[str, list[str]], keysym_lookup: dict[str, str], key_labels: dict[str, str]):
    parts = [p.strip() for p in raw.split("+") if p.strip()]
    if not parts:
        return None
    mods: list[str] = []
    key_token: str | None = None
    for p in parts:
        alias = MOD_ALIASES.get(p.lower())
        if alias:
            if alias not in mods:
                mods.append(alias)
        else:
            key_token = p
    if key_token is None:
        return None
    key_lower = KEY_TOKEN_ALIASES.get(key_token.lower(), key_token.lower())
    key_id = keysym_lookup.get(key_lower) or keysym_lookup.get(key_token.lower())
    # Some layouts expose level-1 keysyms as uppercase names; try original too.
    if not key_id:
        for k, v in keysym_lookup.items():
            if k.lower() == key_lower:
                key_id = v
                break
    qt_keys: list[int] = []
    if key_id and key_id in symbols:
        for sym in symbols[key_id]:
            code = keysym_to_qt(sym)
            if code is not None and code not in qt_keys:
                qt_keys.append(code)
    code = keysym_to_qt(key_token)
    if code is not None and code not in qt_keys:
        qt_keys.append(code)
    # Niri letter keys are usually written uppercase; normalize to lower in lookups.
    key_label = key_labels.get(key_id or "", "") or keysym_to_glyph(key_token) or key_token
    if len(key_label) == 1 and key_label.isalpha():
        key_label = key_label.upper()
    display = []
    for m in mods:
        display.append({"label": MOD_DISPLAY[m], "kind": "modifier"})
    display.append({"label": key_label, "kind": "key"})
    mod_mask = 0
    mod_key_ids = []
    for m in mods:
        mod_mask |= MOD_QT_BITS.get(m, 0)
        kid = MOD_KEY_IDS.get(m)
        if kid and kid not in mod_key_ids:
            mod_key_ids.append(kid)
    return {
        "raw": raw,
        "modifiers": mods,
        "modMask": mod_mask,
        "modKeyIds": mod_key_ids,
        "key": key_token,
        "keyId": key_id,
        "qtKeys": qt_keys,
        "display": display,
        "displayText": " + ".join(d["label"] for d in display),
    }


def is_action(b: Binding, action: str) -> bool:
    if b.action == action:
        return True
    text = b.arg_text
    return b.action in ("spawn-sh", "spawn", "spawn-shell") and (
        f"niri msg action {action}" in text or f"msg action {action}" in text
    )


def spawn_contains(b: Binding, needle: str) -> bool:
    return b.action in ("spawn-sh", "spawn", "spawn-shell") and needle in b.arg_text


TERMINALS = {"kitty", "foot", "alacritty", "wezterm", "ghostty", "konsole", "xterm"}


def is_terminal_spawn(b: Binding) -> bool:
    if b.action not in ("spawn", "spawn-sh", "spawn-shell") or not b.args:
        return False
    first = str(b.args[0]).strip()
    if b.action == "spawn":
        return os.path.basename(first) in TERMINALS
    return first.split()[0] in TERMINALS if first else False


def spawn_command_matches(b: Binding, needle: str) -> bool:
    """Match a command substring at a token boundary (so 'open' != 'openWindow')."""
    if b.action not in ("spawn-sh", "spawn", "spawn-shell"):
        return False
    text = b.arg_text
    start = 0
    while True:
        idx = text.find(needle, start)
        if idx == -1:
            return False
        end = idx + len(needle)
        if (idx == 0 or not text[idx - 1].isalnum()) and (
            end == len(text) or not text[end].isalnum()
        ):
            return True
        start = idx + 1


def lesson_specs():
    # Order = tutorial order. Each match callback returns True for individual binds.
    return [
        {
            "id": "launcher",
            "category": "Caelestia basics",
            "title": "Open the app launcher",
            "instruction": "Press your Caelestia launcher shortcut.",
            "tip": "In real use this opens the app launcher. Type to search, Enter to launch, Esc to close.",
            "match": lambda b: spawn_contains(b, "ipc call drawers toggle launcher"),
        },
        {
            "id": "terminal",
            "category": "Caelestia basics",
            "title": "Launch a terminal",
            "instruction": "Press the shortcut that spawns your terminal.",
            "tip": "Try Mod+Return to open a normal terminal, or Mod+Shift+Return for a floating one.",
            "match": is_terminal_spawn,
        },
        {
            "id": "close_window",
            "category": "Window actions",
            "title": "Close the focused window",
            "instruction": "Press the Niri shortcut to close the focused window.",
            "tip": "This is the safe equivalent of clicking a window's close button.",
            "match": lambda b: is_action(b, "close-window"),
        },
        {
            "id": "focus_left",
            "category": "Navigation",
            "title": "Focus the column to the left",
            "instruction": "Press the shortcut you configured to move focus left.",
            "tip": "Niri scrolls columns horizontally; focus moves between columns, not workspaces.",
            "match": lambda b: is_action(b, "focus-column-left"),
        },
        {
            "id": "focus_right",
            "category": "Navigation",
            "title": "Focus the column to the right",
            "instruction": "Press the shortcut you configured to move focus right.",
            "tip": "H and L are the defaults here; arrow keys work too if you have them bound.",
            "match": lambda b: is_action(b, "focus-column-right"),
        },
        {
            "id": "focus_down",
            "category": "Navigation",
            "title": "Focus the window below",
            "instruction": "Press the shortcut to move focus down inside a column.",
            "tip": "Use K to move back up. J and K are the vertical Vim-style defaults.",
            "match": lambda b: is_action(b, "focus-window-down"),
        },
        {
            "id": "move_column_left",
            "category": "Navigation",
            "title": "Move the focused column left",
            "instruction": "Press the shortcut to move the focused column one position left.",
            "tip": "Moving a column keeps all windows stacked in it together.",
            "match": lambda b: is_action(b, "move-column-left"),
        },
        {
            "id": "move_column_right",
            "category": "Navigation",
            "title": "Move the focused column right",
            "instruction": "Press the shortcut to move the focused column one position right.",
            "tip": "Columns reorder on the scrolling strip without changing their sizes.",
            "match": lambda b: is_action(b, "move-column-right"),
        },
        {
            "id": "maximize",
            "category": "Layout",
            "title": "Maximize the focused column",
            "instruction": "Press the shortcut to toggle maximizing the focused column.",
            "tip": "Maximize-column is different from fullscreen: the bar stays visible and Niri keeps tiling around it.",
            "match": lambda b: is_action(b, "maximize-column") or is_action(b, "toggle-maximize"),
        },
        {
            "id": "cycle_width",
            "category": "Layout",
            "title": "Cycle the column width preset",
            "instruction": "Press the shortcut that cycles column width presets.",
            "tip": "Presets usually step through 33%, 50%, 66%, 80% and 100%.",
            "match": lambda b: is_action(b, "switch-preset-column-width"),
        },
        {
            "id": "float_window",
            "category": "Layout",
            "title": "Toggle window floating",
            "instruction": "Press the shortcut that toggles the focused window between tiled and floating.",
            "tip": "Floating windows can be moved and resized independently of the tiling layout.",
            "match": lambda b: is_action(b, "toggle-window-floating"),
        },
        {
            "id": "center_column",
            "category": "Layout",
            "title": "Center the focused column",
            "instruction": "Press the shortcut that centers the focused column on screen.",
            "tip": "Centering is handy when you have a single narrow column and lots of empty space.",
            "match": lambda b: is_action(b, "center-column"),
        },
        {
            "id": "overview",
            "category": "Workspaces",
            "title": "Toggle the workspace overview",
            "instruction": "Press the shortcut that opens or closes Niri's overview.",
            "tip": "The overview shows all workspaces and windows at once; drag or use arrows to navigate.",
            "match": lambda b: is_action(b, "toggle-overview"),
        },
        {
            "id": "workspace_1",
            "category": "Workspaces",
            "title": "Switch to workspace 1",
            "instruction": "Press the shortcut that switches focus to workspace 1.",
            "tip": "Number keys usually select workspaces 1–9 directly; the same pattern switches to any workspace.",
            "match": lambda b: is_action(b, "focus-workspace") and b.args and str(b.args[0]) == "1",
        },
        {
            "id": "move_to_workspace_1",
            "category": "Workspaces",
            "title": "Move the focused column to workspace 1",
            "instruction": "Press the shortcut that moves the focused column to workspace 1.",
            "tip": "Moving a column to a workspace does not follow it; use Mod+Ctrl+U / Mod+Ctrl+I to move and follow.",
            "match": lambda b: is_action(b, "move-column-to-workspace") and b.args and str(b.args[0]) == "1",
        },
        {
            "id": "dashboard",
            "category": "Caelestia shell",
            "title": "Toggle the dashboard",
            "instruction": "Press the shortcut for your Caelestia dashboard.",
            "tip": "The dashboard shows the clock, weather, media controls and system resources.",
            "match": lambda b: spawn_contains(b, "ipc call drawers toggle dashboard"),
        },
        {
            "id": "utilities",
            "category": "Caelestia shell",
            "title": "Toggle the utilities drawer",
            "instruction": "Press the shortcut for the Caelestia utilities drawer.",
            "tip": "Utilities holds idle inhibit, screen recording and quick toggles such as Wi-Fi, Bluetooth and DND.",
            "match": lambda b: spawn_contains(b, "ipc call drawers toggle utilities"),
        },
        {
            "id": "notifications",
            "category": "Caelestia shell",
            "title": "Toggle the notifications sidebar",
            "instruction": "Press the shortcut that opens the notification dock.",
            "tip": "The sidebar collects recent notifications; the top-right panel shows transient toasts.",
            "match": lambda b: spawn_contains(b, "ipc call drawers toggle sidebar"),
        },
        {
            "id": "power_menu",
            "category": "Caelestia shell",
            "title": "Open the power menu",
            "instruction": "Press the shortcut that opens the session/power menu.",
            "tip": "From here you can lock, suspend, restart or shut down the machine.",
            "match": lambda b: spawn_contains(b, "ipc call drawers toggle session"),
        },
        {
            "id": "screenshot",
            "category": "Caelestia tools",
            "title": "Open the screenshot picker",
            "instruction": "Press the shortcut for the Caelestia screenshot tool.",
            "tip": "The picker supports area capture, window capture and full-screen capture.",
            "match": lambda b: spawn_command_matches(b, "ipc call picker open"),
        },
        {
            "id": "hotkeys",
            "category": "Caelestia tools",
            "title": "Show the hotkey cheatsheet",
            "instruction": "Press the shortcut that opens the Caelestia hotkey cheatsheet.",
            "tip": "The cheatsheet is searchable and lists every important Niri and Caelestia shortcut.",
            "match": lambda b: spawn_contains(b, "ipc call hotkeys toggle"),
        },
        {
            "id": "lock",
            "category": "Caelestia tools",
            "title": "Lock the session",
            "instruction": "Press the shortcut that locks the screen.",
            "tip": "Locking is edge-triggered: only this shortcut, idle timeout or sleep triggers it.",
            "match": lambda b: spawn_contains(b, "ipc call lock lock"),
        },
    ]


def build_keyboard(layout: str, variant: str, options: str, warnings: list[str]):
    keymap_symbols = compile_keymap(layout, variant, options, warnings)
    symbols: dict[str, list[str]] = {}
    for key_id, fallback in FALLBACK_US_SYMBOLS.items():
        symbols[key_id] = keymap_symbols.get(key_id, fallback)

    # Build keysym -> key id lookup, preferring level-0 (base) symbols.
    keysym_lookup: dict[str, str] = {}
    for key_id, syms in symbols.items():
        for level, sym in enumerate(syms):
            if not sym or sym == "NoSymbol":
                continue
            for candidate in (sym.lower(), sym):
                keysym_lookup.setdefault(candidate, key_id)

    key_labels: dict[str, str] = {}
    keys_output = []
    key_by_qt: dict[str, str] = {}

    def add_key(key_id: str, x: float, y: float, w: float, h: float, modifier: bool = False):
        syms = symbols.get(key_id, FALLBACK_US_SYMBOLS.get(key_id, []))
        base = syms[0] if syms else ""
        shifted = syms[1] if len(syms) > 1 else ""
        altgr = syms[2] if len(syms) > 2 else ""
        special = SPECIAL_KEY_LABELS.get(key_id)
        if special:
            label = special
            shift_label = ""
            alt_label = ""
        else:
            label = keysym_to_glyph(base)
            if len(label) == 1 and label.isalpha():
                label = label.upper()
            shift_glyph = keysym_to_glyph(shifted) if shifted else ""
            if len(shift_glyph) == 1 and shift_glyph.isalpha():
                shift_upper = shift_glyph.upper()
                shift_label = "" if (label.isalpha() and shift_upper == label.upper()) else shift_upper
            else:
                shift_label = shift_glyph if shift_glyph != label else ""
            alt_glyph = keysym_to_glyph(altgr) if altgr else ""
            alt_label = (
                alt_glyph
                if (
                    alt_glyph
                    and alt_glyph.lower() != label.lower()
                    and alt_glyph.lower() != shift_label.lower()
                )
                else ""
            )
        if not label:
            label = key_id
        key_labels[key_id] = label
        for sym in syms:
            code = keysym_to_qt(sym)
            if code is not None:
                key_by_qt.setdefault(str(code), key_id)
        keys_output.append({
            "id": key_id,
            "x": round(x, 3),
            "y": round(y, 3),
            "w": round(w, 3),
            "h": round(h, 3),
            "label": label,
            "shift": shift_label,
            "alt": alt_label,
            "modifier": modifier,
        })

    row_y = 0.0
    for row in MAIN_ROWS:
        cursor = 0.0
        for key_id, width in row:
            add_key(key_id, cursor + 0.05, row_y + 0.05, width - 0.1, 0.92, key_id in MOD_KEY_IDS.values())
            cursor += width
        row_y += 1.13

    # Arrow cluster to the right of the main block.
    base_x = 15.25
    y_row4 = 4.52
    y_row5 = 5.65
    add_key("UP", base_x + 1 + 0.05, y_row4 + 0.05, 0.9, 0.92)
    add_key("LEFT", base_x + 0.05, y_row5 + 0.05, 0.9, 0.92)
    add_key("DOWN", base_x + 1 + 0.05, y_row5 + 0.05, 0.9, 0.92)
    add_key("RGHT", base_x + 2 + 0.05, y_row5 + 0.05, 0.9, 0.92)

    keyboard = {
        "layout": layout or "us",
        "variant": variant or "",
        "options": options or "",
        "display": (layout or "us") + ((" · " + variant) if variant else ""),
        "width": 18.2,
        "height": 6.7,
        "keys": keys_output,
        "keyByQtKey": key_by_qt,
    }
    key_id_set = {k["id"] for k in keys_output}
    return keyboard, symbols, keysym_lookup, key_labels, key_id_set


def build_tutorial_data(config_path: Path) -> dict:
    warnings: list[str] = []
    top_nodes, load_warnings = load_config_tree(config_path)
    warnings.extend(load_warnings)

    layout = "us"
    variant = ""
    options = ""
    found_xkb = False
    bindings: list[Binding] = []
    order = 0

    def walk(node: Node, source: Path, ancestors: tuple[str, ...]):
        nonlocal layout, variant, options, found_xkb
        if node.name == "binds":
            for child in node.children:
                b = record_binding(child, source, order)
                if b:
                    bindings.append(b)
            return
        if node.name == "xkb" and "input" in ancestors:
            found_xkb = True
            for child in node.children:
                if child.name == "layout" and child.args:
                    layout = str(child.args[0])
                elif child.name == "variant" and child.args:
                    variant = str(child.args[0])
                elif child.name == "options" and child.args:
                    options = str(child.args[0])
            return
        for child in node.children:
            walk(child, source, ancestors + (node.name,))

    for node, source in top_nodes:
        walk(node, source, ())

    if not found_xkb:
        warnings.append("no input { keyboard { xkb { ... } } } found; using us layout")
    if not layout:
        layout = "us"

    keyboard, symbols, keysym_lookup, key_labels, rendered_ids = build_keyboard(
        layout, variant, options, warnings
    )

    # Parse every chord once.
    parsed_chords: dict[str, dict | None] = {}
    for b in bindings:
        if b.chord_raw not in parsed_chords:
            parsed_chords[b.chord_raw] = parse_chord(
                b.chord_raw, symbols, keysym_lookup, key_labels
            )

    chord_action_counts: dict[str, set[str]] = {}
    for b in bindings:
        chord_action_counts.setdefault(b.chord_raw, set()).add(b.action)

    # Prefer bindings the user gave hotkey-overlay titles, non-arrow and
    # non-Print chords, keys our on-screen keyboard can highlight, and chords
    # that are not shadowed by another action in the config.
    def binding_score(b: Binding, chord: dict) -> int:
        score = 0
        if b.title:
            score += 100
        if chord.get("keyId") in rendered_ids:
            score += 50
        if len(chord_action_counts.get(b.chord_raw, set())) > 1:
            score -= 160
        if chord.get("keyId") in ("LEFT", "RGHT", "UP", "DOWN"):
            score -= 20
        if chord.get("keyId") == "PRSC":
            score -= 15
        score -= len(chord.get("modifiers", []))
        return score

    lessons = []
    for spec in lesson_specs():
        matches = []
        seen_raw = set()
        for b in bindings:
            if not spec["match"](b):
                continue
            chord = parsed_chords.get(b.chord_raw)
            if not chord or chord["raw"] in seen_raw:
                continue
            seen_raw.add(chord["raw"])
            matches.append((binding_score(b, chord), b.order, chord))
        if not matches:
            continue
        unshadowed = [
            m for m in matches
            if len(chord_action_counts.get(m[2]["raw"], set())) <= 1
        ]
        if unshadowed:
            matches = unshadowed
        matches.sort(key=lambda item: (-item[0], item[1]))
        chords = [m[2] for m in matches]
        lessons.append({
            "id": spec["id"],
            "category": spec["category"],
            "title": spec["title"],
            "instruction": spec["instruction"],
            "tip": spec["tip"],
            "chords": chords,
            "primary": chords[0],
        })

    data = {
        "ok": True,
        "configPath": str(config_path),
        "keyboard": keyboard,
        "bindingsCount": len(bindings),
        "lessons": lessons,
        "warnings": warnings,
    }
    return data


def default_config_path() -> Path:
    env = os.environ.get("NIRI_CONFIG")
    if env:
        return Path(env).expanduser()
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return Path(xdg) / "niri" / "config.kdl"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", help="Niri config.kdl path (defaults to NIRI_CONFIG or ~/.config/niri/config.kdl)")
    args = parser.parse_args()
    path = Path(args.config).expanduser() if args.config else default_config_path()
    if not path.exists():
        print(json.dumps({
            "ok": False,
            "error": f"Niri config not found: {path}",
            "configPath": str(path),
            "lessons": [],
            "warnings": [],
            "keyboard": {"layout": "us", "variant": "", "display": "us", "keys": [], "keyByQtKey": {}, "width": 18.2, "height": 6.7},
        }))
        return 0
    try:
        data = build_tutorial_data(path)
    except Exception as e:  # keep the UI informed instead of crashing
        print(json.dumps({
            "ok": False,
            "error": f"{type(e).__name__}: {e}",
            "configPath": str(path),
            "lessons": [],
            "warnings": [],
            "keyboard": {"layout": "us", "variant": "", "display": "us", "keys": [], "keyByQtKey": {}, "width": 18.2, "height": 6.7},
        }))
        return 0
    print(json.dumps(data, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
