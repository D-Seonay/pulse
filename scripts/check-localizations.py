#!/usr/bin/env python3
"""Checks the string catalogs (#95): every key to translate has a translated English value, and the format specifiers
of the English (%@, %lld, %1$@…) are those of the French, with the same type at the same position.

Usage: scripts/check-localizations.py [catalog…]; without arguments, every .xcstrings of the repository outside .build
and DerivedData. Exits 1 as soon as a gap is found, each with its message.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGUAGES = ("fr", "en")
SPECIFIER = re.compile(r"%(?:(\d+)\$)?[-+ 0#']*\d*(?:\.\d+)?(hh|h|ll|l|q|L|z|t|j)?([@dDiuUxXoOfFeEgGcCsSpaA%])")
INTEGER = set("dDiuUxXoOcC")
FLOAT = set("fFeEgGaA")


def catalogs():
    for directory, subdirectories, files in os.walk(ROOT):
        subdirectories[:] = [d for d in subdirectories if d not in (".build", "DerivedData", "node_modules", ".git")]
        for name in files:
            if name.endswith(".xcstrings"):
                yield os.path.join(directory, name)


def specifiers(text):
    """The arguments of a string, by position (from 1): "int", "float" or "object"."""
    arguments = {}
    position = 0
    for match in SPECIFIER.finditer(text):
        explicit, _, conversion = match.groups()
        if conversion == "%":
            continue
        if explicit:
            index = int(explicit)
        else:
            position += 1
            index = position
        kind = "int" if conversion in INTEGER else "float" if conversion in FLOAT else "object"
        arguments[index] = kind
    return arguments


def leaves(localization, path=""):
    """The values of a localization: the plain value, or each case of the variations (plural, device)."""
    if "stringUnit" in localization:
        yield path or "value", localization["stringUnit"]
    for kind, cases in localization.get("variations", {}).items():
        for case, nested in cases.items():
            yield from leaves(nested, f"{path}{kind}.{case} ")
    for name, substitution in localization.get("substitutions", {}).items():
        yield from leaves(substitution, f"{path}substitution {name} ")


def needs_translation(key, entry):
    if entry.get("shouldTranslate") is False:
        return False
    if "fr" in entry.get("localizations", {}):
        return True
    return any(character.isalpha() for character in SPECIFIER.sub("", key))


def check(path):
    errors = []
    with open(path, encoding="utf-8") as handle:
        catalog = json.load(handle)
    relative = os.path.relpath(path, ROOT)
    if catalog.get("sourceLanguage") != "fr":
        errors.append(f"{relative}: the source language must remain French.")
    for key, entry in catalog.get("strings", {}).items():
        if not needs_translation(key, entry):
            continue
        localizations = entry.get("localizations", {})
        source = localizations.get("fr")
        reference = specifiers(key)
        if source and "stringUnit" in source:
            reference = specifiers(source["stringUnit"].get("value", key))
        english = localizations.get("en")
        if english is None:
            errors.append(f"{relative}: « {key} » has no English value.")
            continue
        found = list(leaves(english))
        if not found:
            errors.append(f"{relative}: « {key} » has an empty English value.")
        for where, unit in found:
            value = unit.get("value", "")
            if unit.get("state") != "translated" or not value.strip():
                errors.append(f"{relative}: « {key} » ({where.strip()}) is not translated into English.")
                continue
            arguments = specifiers(value)
            if where.startswith("substitution"):
                continue
            if arguments != reference and not substitutes(value):
                errors.append(f"{relative}: « {key} » ({where.strip()}): specifiers {describe(arguments)} in English, "
                              f"{describe(reference)} in French.")
    return errors


def substitutes(value):
    return "%#@" in value


def describe(arguments):
    return "[" + ", ".join(f"{index}:{kind}" for index, kind in sorted(arguments.items())) + "]"


def main(arguments):
    paths = arguments or sorted(catalogs())
    errors = []
    for path in paths:
        errors.extend(check(path))
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if not errors:
        print(f"{len(paths)} catalogs: every key has its English value, specifiers aligned.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
