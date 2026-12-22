"""Génère PROD_130 : affichage à 2 décimales des nombres décimaux des vues LVME (vues admin).
Affichage seulement (attribut x-scale="2") : les valeurs enregistrées et les calculs ne changent pas.
Arguments : racine des modules, fichier views.jsonl, fichier SQL de sortie."""
import sys, os, re, json, glob, hashlib
import xml.etree.ElementTree as ET

root, views_file, out = sys.argv[1], sys.argv[2], sys.argv[3]

# 1. Champs décimaux par modèle, d'après les domaines de tous les modules
dec = {}
ref = {}
for f in glob.glob(os.path.join(root, '*', 'src', 'main', 'resources', 'domains', '*.xml')):
    try:
        t = ET.parse(f).getroot()
    except ET.ParseError:
        continue
    pkg = None
    for el in t:
        tag = el.tag.split('}')[-1]
        if tag == 'module':
            pkg = el.get('package')
    for ent in t:
        if ent.tag.split('}')[-1] != 'entity':
            continue
        model = (pkg or '') + '.' + ent.get('name')
        for fld in ent:
            tag = fld.tag.split('}')[-1]
            n = fld.get('name')
            if not n:
                continue
            if tag == 'decimal':
                dec.setdefault(model, set()).add(n)
            elif tag in ('many-to-one', 'one-to-one'):
                r = fld.get('ref')
                if r and '.' not in r:
                    r = (pkg or '') + '.' + r
                ref.setdefault(model, {})[n] = r

def is_decimal(model, path):
    parts = path.split('.')
    m = model
    for p in parts[:-1]:
        m = ref.get(m, {}).get(p)
        if not m:
            return False
    return parts[-1] in dec.get(m, set())

FIELD_RE = re.compile(r'<field\b(?:[^>"]|"[^"]*")*>', re.S)  # '>' possible dans un attribut

def fix_tag(tag, model):
    name = re.search(r'\bname="([^"]+)"', tag)
    if not name:
        return tag
    n = name.group(1)
    if n.startswith('$'):
        ok = re.search(r'\btype="decimal"', tag) is not None
    else:
        ok = is_decimal(model, n)
    if not ok:
        return tag
    m = re.search(r'\bx-scale="([^"]*)"', tag)
    if m:
        v = m.group(1)
        if v.isdigit() and int(v) > 2:
            return tag[:m.start()] + 'x-scale="2"' + tag[m.end():]
        return tag
    end = -2 if tag.endswith('/>') else -1
    return tag[:end].rstrip() + ' x-scale="2"' + tag[end:]

stats = []
sql = []
for line in open(views_file, encoding='utf-8'):
    v = json.loads(line)
    model = v.get('model')
    if not model:
        continue
    xml = v['xml']
    # Les champs d'un panel-related / editor vivent dans un autre modèle : on ne traite que les champs
    # directs du modèle de la vue (les sous-listes ont leur propre vue grid, traitée à part).
    pairs = []
    for t in FIELD_RE.findall(xml):
        n = fix_tag(t, model)
        if n != t and (t, n) not in pairs:
            pairs.append((t, n))
    if not pairs:
        continue
    stats.append((v['name'], v['type'], len(pairs)))
    expr = 'xml'
    for t, n in pairs:
        expr = "replace(%s, $LVMEA$%s$LVMEA$, $LVMEB$%s$LVMEB$)" % (expr, t, n)
    sql.append(
        "UPDATE meta_view SET xml = %s, version = version + 1, updated_on = now()\n"
        " WHERE name = '%s' AND type = '%s' AND module IS NULL AND xml <> %s;\n\n" % (expr, v['name'], v['type'], expr))

with open(out, 'w', encoding='utf-8', newline='\n') as o:
    o.write("""-- PROD_130 : nombres décimaux affichés avec 2 chiffres après la virgule sur les écrans LVME
-- (demande de recette du 22/12/2026 : 10,000 colis, 1,4000 de PR, 0,0000 de coef… illisibles).
-- AFFICHAGE SEULEMENT : attribut x-scale="2" ajouté aux champs décimaux des vues admin (formulaires et
-- listes). Les valeurs enregistrées et toutes les règles de calcul (PR net, marge, frais…) sont inchangées.
-- Chaque champ est remplacé balise par balise (indépendant des autres modifications de la vue) ; une
-- balise différente en prod est simplement laissée telle quelle.
-- Généré par livrables/outils/gen_PROD_130_decimales.py. Relançable (2e passage : 0 vue modifiée).
-- Pas de redémarrage nécessaire (F5).
BEGIN;

""")
    o.write(''.join(sql))
    o.write("""
-- Contrôle : vues contenant au moins un x-scale="2"
SELECT count(*) AS vues_a_2_decimales FROM meta_view WHERE module IS NULL AND xml LIKE '%x-scale="2"%';

COMMIT;
""")

for s in stats:
    print('%-55s %-5s %3d' % s)
print('vues modifiées :', len(stats), ' champs :', sum(s[2] for s in stats))
