#!/usr/bin/env python3
"""Converts the MuscleMap silhouettes (upstream Swift files) to the JSON bundled by PulseDesignSystem.

Usage: python3 -I scripts/musclemap_from_swift.py <Sources/MuscleMap/Data directory> <musclemap.json>

Reads `{Female,Male}{Front,Back}Paths.swift` (https://github.com/melihcolpan/MuscleMap, commit
d53ddf4d480b65979f1008b203e6b6eda0e67e54) and rewrites the JSON, keeping its license notice.
"""
import json
import os
import re
import sys

# The regions of `MuscleMapRegion`; the first 13 are overlays (`isOverlay`).
OVERLAYS = {
    "frontDeltoid", "hipFlexors", "innerQuad", "lowerAbs", "lowerChest", "lowerTrapezius", "outerQuad",
    "rearDeltoid", "rhomboids", "serratus", "upperAbs", "upperChest", "upperTrapezius",
}
REGIONS = OVERLAYS | {
    "abs", "adductors", "biceps", "calves", "chest", "deltoids", "forearm", "gluteal", "hamstring", "lowerBack",
    "obliques", "quadriceps", "rotatorCuff", "tibialis", "trapezius", "triceps", "upperBack",
}
# The parts drawn in the body color.
BODY = {"neck", "head", "hair", "hands", "knees", "ankles", "feet"}

# The `BodyViewBox` values of the upstream `BodyPathData.swift`: x, y, width, height.
VIEW_BOXES = {
    ("female", "front"): [0, 0, 650, 1450],
    ("female", "back"): [823, 0, 650, 1450],
    ("male", "front"): [0, 95, 727, 1280],
    ("male", "back"): [718, 95, 727, 1280],
}

PART = re.compile(r"BodyPartPathData\(\s*slug:\s*\.(\w+)(.*?)\n\s*\)", re.S)
KEYS = ("common", "left", "right")


def read_parts(path):
    """The layers of the file, in its order: (name, paths of `common` then `left` then `right`)."""
    with open(path, encoding="utf-8") as handle:
        source = handle.read()
    parts = []
    for match in PART.finditer(source):
        slug, fields = match.groups()
        if slug in REGIONS:
            name = slug
        elif slug in BODY:
            name = "body"
        else:
            raise SystemExit(f"{path}: unknown part '{slug}'")
        paths = []
        for key in KEYS:
            array = re.search(rf"\b{key}:\s*\[(.*?)\]", fields, re.S)
            if array:
                paths += re.findall(r'"([^"]+)"', array.group(1))
        if not paths:
            raise SystemExit(f"{path}: '{slug}' has no path")
        parts.append({"name": name, "paths": paths})
    if not parts:
        raise SystemExit(f"{path}: no part read")
    return parts


def read_side(directory, figure, side):
    parts = read_parts(os.path.join(directory, f"{figure.capitalize()}{side.capitalize()}Paths.swift"))
    # Overlays are drawn on top of the base regions: they come last, in the order of the file.
    layers = [p for p in parts if p["name"] not in OVERLAYS] + [p for p in parts if p["name"] in OVERLAYS]
    body, regions = [], {}
    for layer in layers:
        if layer["name"] == "body":
            body += layer["paths"]
        else:
            regions.setdefault(layer["name"], []).extend(layer["paths"])
    return {"viewBox": VIEW_BOXES[(figure, side)], "body": body, "regions": regions, "layers": layers}


def main(directory, destination):
    with open(destination, encoding="utf-8") as handle:
        document = {"license": json.load(handle)["license"]}
    for figure in ("female", "male"):
        document[figure] = {side: read_side(directory, figure, side) for side in ("front", "back")}
    with open(destination, "w", encoding="utf-8") as handle:
        json.dump(document, handle, ensure_ascii=False, indent=1)
        handle.write("\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
