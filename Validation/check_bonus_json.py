#!/usr/bin/env python3
"""Validate bonus JSON structure; actual locations still need human verification."""
import json
import math
import sys
from pathlib import Path


def validate(data):
    errors = []

    def check(condition, message):
        if not condition:
            errors.append(message)

    def coordinates(item, label):
        lat, lon = item.get('lat'), item.get('lon')
        check((lat is None) == (lon is None), label + ': lat/lon gemeinsam befüllen')
        if lat is None and lon is None:
            return
        valid = all(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) for x in (lat, lon))
        check(valid, label + ': Koordinaten müssen endliche Zahlen sein')
        if valid:
            check(-90 <= lat <= 90 and -180 <= lon <= 180, label + ': Koordinaten außerhalb des gültigen Bereichs')
            check(lat != 0 or lon != 0, label + ': (0, 0) ist kein nutzbarer Tiroler Standort')

    if not isinstance(data, dict):
        return ['Wurzel muss ein JSON-Objekt sein']
    check(type(data.get('version')) is int and data['version'] > 0, 'version muss eine positive Ganzzahl sein')
    partners = data.get('partners')
    if not isinstance(partners, list) or not partners:
        return errors + ['partners muss eine nicht leere Liste sein']
    names = set()
    for index, partner in enumerate(partners):
        if not isinstance(partner, dict):
            errors.append(f'partners[{index}] muss ein Objekt sein')
            continue
        name = partner.get('name')
        label = name if isinstance(name, str) and name.strip() else f'partners[{index}]'
        for key in ['name', 'discount', 'detail', 'category']:
            value = partner.get(key)
            check(isinstance(value, str) and bool(value.strip()), label + ': ' + key + ' fehlt/leer')
        if isinstance(name, str):
            normalized = name.strip().casefold()
            check(normalized not in names, label + ': doppelter Partnername')
            names.add(normalized)
        uses = partner.get('maxUses', 0)
        check(type(uses) is int and uses >= 0, label + ': maxUses muss eine Ganzzahl >= 0 sein')
        for key in ['code', 'website', 'address', 'locationType']:
            value = partner.get(key)
            check(value is None or isinstance(value, str), label + ': ' + key + ' muss Text/null sein')
        kind = partner.get('locationType')
        check(kind in [None, 'physical', 'mixed', 'online', 'unknown'], label + ': unbekannter locationType')
        coordinates(partner, label)
        locations = partner.get('locations')
        if locations is None:
            continue
        if not isinstance(locations, list):
            errors.append(label + ': locations muss eine Liste sein')
            continue
        check(kind != 'online' or not locations, label + ': Onlineangebot darf keine physischen Standorte enthalten')
        ids = set()
        for location in locations:
            if not isinstance(location, dict):
                errors.append(label + ': Standort muss ein Objekt sein')
                continue
            ident = location.get('id')
            loclabel = label + '/' + (ident if isinstance(ident, str) else '?')
            check(isinstance(ident, str) and bool(ident.strip()), loclabel + ': stabile id fehlt')
            if isinstance(ident, str):
                check(ident not in ids, loclabel + ': doppelte Standort-ID')
                ids.add(ident)
            check(isinstance(location.get('name'), str) and bool(location['name'].strip()), loclabel + ': Name fehlt')
            check(location.get('address') is None or isinstance(location['address'], str), loclabel + ': Adresse muss Text/null sein')
            coordinates(location, loclabel)
        if locations and isinstance(locations[0], dict):
            for key in ['lat', 'lon']:
                check(partner.get(key) == locations[0].get(key), label + ': Legacy-' + key + ' weicht vom ersten Standort ab')
    return errors


if __name__ == '__main__':
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path('BonusDataUpdate/bonuspartners.json')
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        print('Datei kann nicht gelesen werden:', error, file=sys.stderr)
        sys.exit(1)
    problems = validate(data)
    if problems:
        print('\n'.join(problems), file=sys.stderr)
        sys.exit(1)
    print(f"Struktur gültig: Version {data['version']}, {len(data['partners'])} Partner. Standorte fachlich separat prüfen.")
