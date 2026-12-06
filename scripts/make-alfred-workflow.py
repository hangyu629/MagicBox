#!/usr/bin/env python3
"""生成 Alfred 工作流：关键词 mb 列出 MagicBox 的工具，回车打开对应链接。"""
import pathlib
import plistlib
import zipfile

SCRIPT = '''cat "$HOME/Library/Application Support/MagicBox/alfred.json" 2>/dev/null \\
  || echo '{"items":[{"title":"请先打开一次 MagicBox","valid":false}]}'
'''
FILTER, OPEN = "9C1B2E10-4A77-4C55-9D0E-6B1F0A3C5E01", "9C1B2E10-4A77-4C55-9D0E-6B1F0A3C5E02"
info = {
    "bundleid": "local.magicbox.alfred",
    "name": "MagicBox",
    "description": "跳转到 MagicBox 的工具",
    "createdby": "MagicBox",
    "version": "1.0",
    "readme": "输入 mb 列出工具，回车打开。",
    "objects": [
        {"uid": FILTER, "type": "alfred.workflow.input.scriptfilter", "version": 3, "config": {
            "keyword": "mb", "withspace": True, "argumenttype": 1, "title": "MagicBox", "subtext": "打开工具",
            "runningsubtext": "", "script": SCRIPT, "scriptfile": "", "type": 0, "scriptargtype": 1, "escaping": 102,
            "alfredfiltersresults": True, "alfredfiltersresultsmatchmode": 2, "argumenttreatemptyqueryasnil": True,
            "argumenttrimmode": 0, "queuemode": 1, "queuedelaymode": 0, "queuedelaycustom": 3,
            "queuedelayimmediatelyinitially": True,
        }},
        {"uid": OPEN, "type": "alfred.workflow.action.openurl", "version": 1, "config": {
            "url": "{query}", "browser": "", "spaces": "", "utf8": True,
            "skipqueryencode": True, "skipvarencode": True,
        }},
    ],
    "connections": {FILTER: [{"destinationuid": OPEN, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]},
    "uidata": {FILTER: {"xpos": 60, "ypos": 60}, OPEN: {"xpos": 320, "ypos": 60}},
}
root = pathlib.Path(__file__).resolve().parent.parent
out = root / "integrations/alfred/MagicBox.alfredworkflow"
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("info.plist", plistlib.dumps(info))
    z.write(root / "integrations/alfred/icon.png", "icon.png")
print(out)
