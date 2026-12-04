#!/usr/bin/env python3
"""Vérifie les catalogues de chaînes (#95) : chaque clé à traduire a une valeur anglaise traduite, et les spécificateurs de format
de l'anglais (%@, %lld, %1$@…) sont ceux du français, avec le même type à la même position.

Usage : scripts/check-localizations.py [catalogue…] ; sans argument, tous les .xcstrings du dépôt hors .build et DerivedData.
Code 1 dès qu'un écart est trouvé, chacun avec son message.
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
    """Les arguments d'une chaîne, par position (à partir de 1) : « int », « float » ou « object »."""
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
    """Les valeurs d'une localisation : la valeur simple, ou chaque cas des variantes (pluriel, appareil)."""
    if "stringUnit" in localization:
        yield path or "valeur", localization["stringUnit"]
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
        errors.append(f"{relative} : la langue source doit rester le français.")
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
            errors.append(f"{relative} : « {key} » n'a pas de valeur anglaise.")
            continue
        found = list(leaves(english))
        if not found:
            errors.append(f"{relative} : « {key} » a une valeur anglaise vide.")
        for where, unit in found:
            value = unit.get("value", "")
            if unit.get("state") != "translated" or not value.strip():
                errors.append(f"{relative} : « {key} » ({where.strip()}) n'est pas traduite en anglais.")
                continue
            arguments = specifiers(value)
            if where.startswith("substitution"):
                continue
            if arguments != reference and not substitutes(value):
                errors.append(f"{relative} : « {key} » ({where.strip()}) : spécificateurs {describe(arguments)} en anglais, "
                              f"{describe(reference)} en français.")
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
        print(f"erreur : {error}", file=sys.stderr)
    if not errors:
        print(f"{len(paths)} catalogues : chaque clé a sa valeur anglaise, spécificateurs alignés.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
