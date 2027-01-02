"""Restore semantic names and hierarchy on cell_su7 output without redrawing its shapes."""
import hashlib
import json
from pathlib import Path
import re
import sys
from xml.etree import ElementTree as ET

from pptx import Presentation


def restore(svg, exported, output):
    cache = json.loads((exported.parent/'.cell-ppt-cache/geometry-cache.json').read_bytes())
    if cache['source_sha256'] != hashlib.sha256(svg.read_bytes()).hexdigest():
        raise ValueError('cell_su7 cache does not match this SVG')
    deck = Presentation(exported)
    shapes = deck.slides[0].shapes
    atoms = {a['objectName']: a['sourceId'] for a in cache['atoms']}
    objects = {}
    for shape in shapes:
        key = atoms[re.sub(r'_PAINT_\d+$', '', shape.name)]
        objects.setdefault(key, []).append(shape)
    if len(objects) != len(atoms):
        raise ValueError('Missing native atom or duplicate object id')
    shapes.turbo_add_enabled = True

    def group(name, members):
        tree = members[0].element.getparent()
        index = tree.index(members[0].element)
        if list(tree)[index:index+len(members)] != [s.element for s in members]:
            raise ValueError('Non-contiguous layers, refusing to change paint order')
        result = shapes.add_group_shape(members)
        tree.insert(index, result.element)
        result.name = name
        return result

    # The native writer can split one source object into adjacent fill and stroke shapes.
    named = {}
    for key, members in objects.items():
        if len(members) == 1:
            members[0].name = key
            named[key] = members[0]
        else:
            named[key] = group(key, members)

    def visit(node):
        key = node.get('id')
        tag = node.tag.split('}')[-1]
        if tag not in ('svg', 'g', 'a', 'switch'):
            return [named[key]] if key in named else []
        members = [shape for child in node for shape in visit(child)]
        if tag == 'g' and key and members:
            return [group(key, members)]
        return members

    visit(ET.parse(svg).getroot())
    with output.open('xb') as stream:
        deck.save(stream)


if __name__ == '__main__':
    restore(*map(Path, sys.argv[1:]))
