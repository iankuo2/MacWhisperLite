#!/usr/bin/env python3
"""
MacWhisperLite Swift dependency graph generator.

Scans Swift source files and generates:
  - MacWhisperLite_DependencyGraph.dot
  - MacWhisperLite_DependencyGraph.svg
  - MacWhisperLite_DependencyGraph.pdf
  - MacWhisperLite_FileInventory.csv
  - MacWhisperLite_Relationships.csv

No third-party Python packages required. Graphviz 'dot' is required for SVG/PDF.
This is a heuristic source analyzer, not a full Swift compiler/type checker.
"""

from __future__ import annotations

import argparse
import csv
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

SKIP_DIRS = {
    ".git", ".build", "DerivedData", "Pods", "Carthage",
    ".swiftpm", "build", "node_modules"
}

COLORS = {
    "View": "#DCEBFF",
    "ViewModel": "#DDF5E3",
    "Engine": "#FFE5CC",
    "Protocol": "#EADFFF",
    "Audio": "#FFF3BF",
    "Model": "#E5E7EB",
    "Persistence": "#FCE1EE",
    "Other": "#F3F4F6",
    "External": "#FFFFFF",
}

def category_for(filename: str, source: str) -> str:
    name = filename.lower()
    text = source.lower()

    if "viewmodel" in name:
        return "ViewModel"
    if "view" in name or "swiftui" in text:
        return "View"
    if "engine" in name or "whispercpp" in name or "whisperkit" in name:
        return "Engine"
    if "protocol" in name or re.search(r"\bprotocol\s+\w+", source):
        return "Protocol"
    if "audio" in name or "conversion" in name or "whisperservice" in name:
        return "Audio"
    if "model" in name or re.search(r"\benum\s+WhisperModel\b", source):
        return "Model"
    if "history" in name or "persistence" in name or "database" in name:
        return "Persistence"
    return "Other"

def clean_source(source: str) -> str:
    # Remove comments and string literals approximately, to reduce false matches.
    source = re.sub(r"/\*.*?\*/", " ", source, flags=re.S)
    source = re.sub(r"//.*", " ", source)
    source = re.sub(r'"(?:\\.|[^"\\])*"', '""', source)
    return source

def analyze_file(path: Path, source: str) -> dict:
    clean = clean_source(source)
    imports = set(re.findall(r"(?m)^\s*import\s+(?:\w+\s+)?([A-Za-z_]\w*)", clean))
    # Detect declarations such as class Foo, actor Foo, struct Foo, enum Foo, protocol Foo.
    declarations = set(re.findall(
        r"\b(?:class|actor|struct|enum|protocol|typealias)\s+([A-Za-z_]\w*)", clean
    ))
    # Capture basic protocol conformance / inheritance lists.
    conformances = set()
    for match in re.finditer(
        r"\b(?:class|actor|struct|enum)\s+\w+\s*:\s*([^{\n]+)", clean
    ):
        conformances.update(
            item.strip() for item in match.group(1).split(",")
            if re.match(r"^[A-Za-z_]\w*(?:\s*<.*>)?$", item.strip())
        )
    return {
        "path": path,
        "filename": path.name,
        "source": source,
        "clean": clean,
        "imports": imports,
        "declarations": declarations,
        "conformances": conformances,
        "category": category_for(path.name, source),
    }

def main():
    parser = argparse.ArgumentParser(description="Generate a MacWhisperLite Swift dependency graph.")
    parser.add_argument("project", nargs="?", default=".", help="Path to project root (default: current directory)")
    parser.add_argument("--out", default="Documentation/Generated", help="Output directory relative to project root")
    args = parser.parse_args()

    root = Path(args.project).expanduser().resolve()
    if not root.exists():
        sys.exit(f"Project directory not found: {root}")

    swift_files = [
        p for p in root.rglob("*.swift")
        if not any(part in SKIP_DIRS for part in p.parts)
    ]
    if not swift_files:
        sys.exit(f"No Swift files found under {root}")

    records = []
    for path in sorted(swift_files):
        try:
            records.append(analyze_file(path, path.read_text(errors="replace")))
        except OSError as exc:
            print(f"Skipping {path}: {exc}", file=sys.stderr)

    # Map each declared type to the file(s) declaring it.
    type_to_files = defaultdict(set)
    for rec in records:
        for declared_type in rec["declarations"]:
            type_to_files[declared_type].add(rec["path"])

    # Edges are source-file -> target-file: source uses/implements target.
    edges = set()
    for rec in records:
        for protocol_name in rec["conformances"]:
            for target in type_to_files.get(protocol_name, set()):
                if target != rec["path"]:
                    edges.add((rec["path"], target, "conforms to"))
        for type_name, target_files in type_to_files.items():
            if type_name in rec["declarations"]:
                continue
            # Search cleaned source for other files' declared types.
            if re.search(r"\b" + re.escape(type_name) + r"\b", rec["clean"]):
                for target in target_files:
                    if target != rec["path"]:
                        edges.add((rec["path"], target, "references"))

    # Make a node ID per source file, with relative path labels.
    node_ids = {rec["path"]: f"f{i}" for i, rec in enumerate(records)}
    out_dir = (root / args.out).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    dot_path = out_dir / "MacWhisperLite_DependencyGraph.dot"
    svg_path = out_dir / "MacWhisperLite_DependencyGraph.svg"
    pdf_path = out_dir / "MacWhisperLite_DependencyGraph.pdf"
    inventory_path = out_dir / "MacWhisperLite_FileInventory.csv"
    relationships_path = out_dir / "MacWhisperLite_Relationships.csv"

    with dot_path.open("w", encoding="utf-8") as f:
        f.write('digraph MacWhisperLite {\n')
        f.write('  graph [rankdir=LR, bgcolor="white", pad="0.25", nodesep="0.35", ranksep="0.8", splines=ortho, fontname="Helvetica", label="MacWhisperLite — Swift File Relationship Map", labelloc=t, fontsize=20];\n')
        f.write('  node [shape=box, style="rounded,filled", fontname="Helvetica", fontsize=10, margin="0.14,0.08", color="#64748B"];\n')
        f.write('  edge [fontname="Helvetica", fontsize=8, color="#64748B", arrowsize=0.7];\n')

        for rec in records:
            node = node_ids[rec["path"]]
            label = root.name + "/" + str(rec["path"].relative_to(root))
            color = COLORS.get(rec["category"], COLORS["Other"])
            declarations = ", ".join(sorted(rec["declarations"])) or "No top-level type detected"
            safe_label = label.replace('"', r'\\"')
            safe_decl = declarations.replace('"', r'\\"')
            f.write(f'  {node} [fillcolor="{color}", label="{safe_label}\\n{safe_decl}"];\n')

        for source, target, relation in sorted(edges, key=lambda e: (str(e[0]), str(e[1]), e[2])):
            f.write(f'  {node_ids[source]} -> {node_ids[target]} [label="{relation}"];\n')

        # Legend
        f.write('  subgraph cluster_legend { label="File categories"; style="rounded,dashed"; color="#CBD5E1";\n')
        for category, color in COLORS.items():
            if category == "External":
                continue
            f.write(f'    "legend_{category}" [label="{category}", fillcolor="{color}", shape=box, style="filled,rounded"];\n')
        f.write('  }\n')
        f.write('}\n')

    with inventory_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["File", "Category", "Declared Types", "Imports"])
        for rec in records:
            writer.writerow([
                str(rec["path"].relative_to(root)),
                rec["category"],
                "; ".join(sorted(rec["declarations"])),
                "; ".join(sorted(rec["imports"])),
            ])

    with relationships_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["Source File", "Target File", "Relationship"])
        for source, target, relation in sorted(edges, key=lambda e: (str(e[0]), str(e[1]), e[2])):
            writer.writerow([str(source.relative_to(root)), str(target.relative_to(root)), relation])

    dot = subprocess.run(["dot", "-Tsvg", str(dot_path), "-o", str(svg_path)], capture_output=True, text=True)
    if dot.returncode != 0:
        print("Graphviz SVG generation failed:", dot.stderr, file=sys.stderr)
        sys.exit(dot.returncode)

    pdf = subprocess.run(["dot", "-Tpdf", str(dot_path), "-o", str(pdf_path)], capture_output=True, text=True)
    if pdf.returncode != 0:
        print("Graphviz PDF generation failed:", pdf.stderr, file=sys.stderr)
        sys.exit(pdf.returncode)

    print(f"Scanned {len(records)} Swift files.")
    print(f"Detected {len(edges)} file-to-file relationships.")
    print("\\nGenerated files:")
    for path in [dot_path, svg_path, pdf_path, inventory_path, relationships_path]:
        print(f"  {path}")

if __name__ == "__main__":
    main()
