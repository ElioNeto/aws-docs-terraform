"""
Pós-processa SVGs gerados pelo Graphviz:
- Remove width/height fixos → herda do container CSS
- Mantém viewBox para aspect ratio correto
"""
from pathlib import Path
import re

DIAGRAMS_DIR = Path("docs/assets/diagrams")

for svg_file in sorted(DIAGRAMS_DIR.glob("*.svg")):
    original = svg_file.read_text()

    # Remove fixed width and height, keep viewBox
    modified = re.sub(
        r'<svg width="[^"]*" height="[^"]*" viewBox="([^"]*)"',
        r'<svg viewBox="\1"',
        original,
    )

    # Add xmlns if not present
    if 'xmlns="http://www.w3.org/2000/svg"' not in modified:
        modified = modified.replace(
            '<svg viewBox=',
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox=',
        )

    if modified != original:
        svg_file.write_text(modified)
        print(f"✓ {svg_file.name}")
    else:
        print(f"  {svg_file.name} (already clean)")
