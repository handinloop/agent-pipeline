#!/usr/bin/env python3
"""Write docs/reference.md from the reusable workflows' inputs and secrets.

Usage: scripts/gen-reference.py [--check]   (--check fails if the file is out of date)
"""
import pathlib
import sys

import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "reference.md"


def cell(v):
    return str(v).replace("|", "\\|").replace("\n", " ")


def render():
    lines = [
        "# Reference: inputs and secrets",
        "",
        "Generated from `.github/workflows/*.yml` by `scripts/gen-reference.py`; don't edit by hand.",
        "",
    ]
    for path in sorted((ROOT / ".github" / "workflows").glob("*.yml")):
        doc = yaml.safe_load(path.read_text())
        on = doc.get(True) or doc.get("on") or {}
        call = on.get("workflow_call") if isinstance(on, dict) else None
        if call is None:
            continue
        call = call or {}
        lines += [f"## `{path.name}`", ""]
        inputs = call.get("inputs") or {}
        if inputs:
            lines += ["| Input | Type | Required | Default | Description |", "| --- | --- | --- | --- | --- |"]
            for name, spec in inputs.items():
                default = spec.get("default", "")
                default = f"`{default}`" if default != "" else ""
                lines.append(
                    f"| `{name}` | {spec.get('type', '')} | {'yes' if spec.get('required') else 'no'} "
                    f"| {cell(default)} | {cell(spec.get('description', ''))} |"
                )
            lines.append("")
        secrets = call.get("secrets") or {}
        if secrets:
            lines += ["| Secret | Required | Description |", "| --- | --- | --- |"]
            for name, spec in secrets.items():
                spec = spec or {}
                lines.append(f"| `{name}` | {'yes' if spec.get('required') else 'no'} | {cell(spec.get('description', ''))} |")
            lines.append("")
        if not inputs and not secrets:
            lines += ["No inputs or secrets.", ""]
    return "\n".join(lines).rstrip() + "\n"


if __name__ == "__main__":
    text = render()
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text() != text:
            sys.exit("docs/reference.md is out of date: run scripts/gen-reference.py")
        print("docs/reference.md is up to date")
    else:
        OUT.write_text(text)
        print(f"wrote {OUT.relative_to(ROOT)}")
