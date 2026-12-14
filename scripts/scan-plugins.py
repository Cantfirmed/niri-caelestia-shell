#!/usr/bin/env python3
"""Scan a Caelestia plugins directory and emit validated manifest metadata as JSON."""

import json
import os
import re
import sys
from pathlib import Path

ID_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")
VALID_POSITIONS = {"left", "right", "center", "fullscreen"}
VALID_FOCUS = {"exclusive", "onDemand", "none"}


def resolve_safe(plugin_dir: Path, rel_path: str) -> tuple[Path | None, str | None]:
    if not isinstance(rel_path, str) or not rel_path.strip():
        return None, "Entry path must be a non-empty string"
    if os.path.isabs(rel_path):
        return None, f"Entry path must be relative: {rel_path}"
    base = plugin_dir.resolve()
    target = (base / rel_path).resolve()
    try:
        target.relative_to(base)
    except ValueError:
        return None, f"Entry path escapes plugin directory: {rel_path}"
    if not target.is_file():
        return None, f"Entry file not found: {rel_path}"
    return target, None


def load_plugin(entry: Path) -> dict | None:
    manifest_path = entry / "manifest.json"
    if not manifest_path.is_file():
        return None

    dir_id = entry.name
    base_record = {
        "id": dir_id,
        "name": dir_id,
        "version": "",
        "description": "",
        "author": "",
        "category": "Installed",
        "icon": "extension",
        "defaultEnabled": True,
        "dir": str(entry.resolve()),
        "hasService": False,
        "serviceUrl": "",
        "hasPanel": False,
        "panelUrl": "",
        "panelPosition": "center",
        "keyboardFocus": "exclusive",
        "shortcutHint": "",
        "valid": False,
        "error": "",
    }

    try:
        with manifest_path.open("r", encoding="utf-8") as fh:
            raw = json.load(fh)
    except Exception as exc:
        base_record["error"] = f"Invalid manifest.json: {exc}"
        return base_record

    if not isinstance(raw, dict):
        base_record["error"] = "manifest.json root must be a JSON object"
        return base_record

    plugin_id = str(raw.get("id") or dir_id).strip()
    base_record["id"] = plugin_id
    base_record["name"] = str(raw.get("name") or plugin_id).strip() or plugin_id
    base_record["version"] = str(raw.get("version") or "").strip()
    base_record["description"] = str(raw.get("description") or "").strip()
    base_record["author"] = str(raw.get("author") or "").strip()
    base_record["category"] = str(raw.get("category") or "Installed").strip() or "Installed"
    base_record["icon"] = str(raw.get("icon") or "extension").strip() or "extension"
    base_record["defaultEnabled"] = bool(raw.get("defaultEnabled", True))

    if not ID_RE.match(plugin_id):
        base_record["error"] = (
            f"Invalid plugin id '{plugin_id}' (use lowercase letters, digits, '-' or '_')"
        )
        return base_record

    service_rel = raw.get("service")
    if service_rel:
        svc_path, err = resolve_safe(entry, service_rel)
        if err:
            base_record["error"] = f"Service: {err}"
            return base_record
        base_record["hasService"] = True
        base_record["serviceUrl"] = svc_path.as_uri()

    panel_raw = raw.get("panel")
    if panel_raw:
        if isinstance(panel_raw, str):
            panel_cfg = {"entry": panel_raw}
        elif isinstance(panel_raw, dict):
            panel_cfg = panel_raw
        else:
            base_record["error"] = "manifest.json 'panel' must be an object or relative path string"
            return base_record

        entry_rel = panel_cfg.get("entry")
        panel_path, err = resolve_safe(entry, entry_rel)
        if err:
            base_record["error"] = f"Panel: {err}"
            return base_record

        position = str(panel_cfg.get("position") or "center").strip()
        if position not in VALID_POSITIONS:
            base_record["error"] = (
                f"Invalid panel.position '{position}' (expected one of: left, right, center, fullscreen)"
            )
            return base_record

        focus = str(panel_cfg.get("keyboardFocus") or "exclusive").strip()
        if focus not in VALID_FOCUS:
            base_record["error"] = (
                f"Invalid panel.keyboardFocus '{focus}' (expected one of: exclusive, onDemand, none)"
            )
            return base_record

        base_record["hasPanel"] = True
        base_record["panelUrl"] = panel_path.as_uri()
        base_record["panelPosition"] = position
        base_record["keyboardFocus"] = focus
        base_record["shortcutHint"] = str(panel_cfg.get("shortcutHint") or "").strip()

    if not base_record["hasService"] and not base_record["hasPanel"]:
        base_record["error"] = "manifest.json must declare at least 'service' or 'panel'"
        return base_record

    base_record["valid"] = True
    return base_record


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1].strip():
        plugins_dir = Path(os.path.expanduser(sys.argv[1]))
    else:
        xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
        plugins_dir = Path(xdg) / "caelestia" / "plugins"

    if not plugins_dir.is_dir():
        print("[]")
        return 0

    results = []
    seen_ids: set[str] = set()
    for child in sorted(plugins_dir.iterdir(), key=lambda p: p.name.lower()):
        if child.name.startswith(".") or not child.is_dir():
            continue
        rec = load_plugin(child)
        if rec is None:
            continue
        if rec["valid"] and rec["id"] in seen_ids:
            rec["valid"] = False
            rec["error"] = f"Duplicate plugin id '{rec['id']}'"
        elif rec["valid"]:
            seen_ids.add(rec["id"])
        results.append(rec)

    results.sort(key=lambda r: (r["category"].lower(), r["name"].lower()))
    print(json.dumps(results))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
