# Static contract check: walks Swift Codable struct definitions and verifies the backend JSON
# decodes structurally (required keys present & non-null, primitive types compatible).
import re, json, sys
src = open(sys.argv[1]).read()
src = re.sub(r'//[^\n]*', '', src)
structs = {}
oneline = re.compile(r'struct (\w+):[^{\n]*\{([^\n]*)\}[ \t]*\n')
for m in oneline.finditer(src):
    fields = {}
    for part in m.group(2).split(';'):
        fm = re.match(r'^\s*(?:let|var) (\w+): ([^={]+?)\s*(=.*)?$', part.strip())
        if fm: fields[fm.group(1)] = (fm.group(2).strip(), fm.group(3) is not None)
    structs[m.group(1)] = fields
src = oneline.sub('\n', src)
for m in re.finditer(r'struct (\w+)[^{]*\{(.*?)\n\}', src, re.S):
    name, body = m.group(1), m.group(2)
    fields = {}
    for line in body.split('\n'):
        line = line.strip()
        # one-line structs: split on ';'
        for part in re.split(r';\s*', line):
            fm = re.match(r'^(?:let|var) (\w+): ([^={]+?)\s*(=.*)?$', part.strip())
            if fm and '{' not in part:
                fields[fm.group(1)] = (fm.group(2).strip(), fm.group(3) is not None)
    structs[name] = fields
errors = []
LOOSE = {'StatValue', 'FlexInt'}
def check(value, typ, path):
    typ = typ.strip()
    if typ.endswith('?'):
        if value is None: return
        return check(value, typ[:-1], path)
    if typ in LOOSE: return
    if value is None:
        errors.append(f'{path}: null for non-optional {typ}'); return
    if typ.startswith('[') and typ.endswith(']'):
        inner = typ[1:-1]
        if ':' in inner: return
        if not isinstance(value, list): errors.append(f'{path}: expected array'); return
        for i, v in enumerate(value): check(v, inner, f'{path}[{i}]')
        return
    if typ.startswith('Set<'):
        if not isinstance(value, list): errors.append(f'{path}: expected array for Set')
        return
    if typ in LOOSE: return
    prim = {'Int': int, 'Double': (int, float), 'String': str, 'Bool': bool, 'Date': str, 'URL': str}
    if typ in prim:
        if typ == 'Int' and isinstance(value, bool): errors.append(f'{path}: bool for Int')
        elif not isinstance(value, prim[typ]) or (typ == 'Int' and isinstance(value, float)):
            errors.append(f'{path}: expected {typ}, got {type(value).__name__} {value!r}')
        return
    if typ not in structs:
        errors.append(f'{path}: unknown type {typ}'); return
    if not isinstance(value, dict): errors.append(f'{path}: expected object for {typ}'); return
    for fname, (ftyp, has_default) in structs[typ].items():
        if fname not in value:
            if not ftyp.endswith('?') and not has_default: errors.append(f'{path}.{fname}: missing required ({ftyp})')
            continue
        check(value[fname], ftyp, f'{path}.{fname}')

cases = {'match-centre.json': 'MatchCentre', 'fixtures.json': 'FixturesEnvelope', 'extras.json': 'MatchExtras', 'player.json': 'PlayerDetail'}
base = sys.argv[2]
for f, t in cases.items():
    check(json.load(open(base + f)), t, f)
print(f'{len(structs)} structs parsed')
print('\n'.join(errors) if errors else 'CONTRACT OK: all sample payloads match Swift models')
sys.exit(1 if errors else 0)
