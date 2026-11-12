-- =====================================================================
-- MIGRATION GESCOM — étape 15 : factures et avoirs clients et fournisseurs (table FACT_SUIVI, 2013-2026)
--   Décisions du 12/11/2026 (note « Reprise GESCOM : facturation et comptabilité ») : toutes les factures sont
--   reprises en factures Axelor consultables, sans écriture comptable ; les factures non soldées restent ouvertes
--   une par une avec leur reste dû et leur échéance.
--   FACT_SUIVI : une ligne par facture, avoir ou acompte (37 832), clients (TYPE_TIERS C) et fournisseurs (F), avec
--   montants HT / TVA / TTC, détail par taux de TVA, port, échéance, mode de règlement, montant réglé.
--   Reprise :
--   - une facture Axelor « Comptabilisée » par ligne FACT_SUIVI (sans écriture : aucune pièce comptable n'est créée) :
--     facture client / avoir client / facture fournisseur / avoir fournisseur ; n° = n° GESCOM (fournisseurs :
--     FF-<code fournisseur>-<n°>, le n° GESCOM dans « N° facture fournisseur ») ; un n° en double reçoit le suffixe
--     -<id GESCOM> ; montants de la facture = montants GESCOM ; réglé et reste dû = FACT_SUIVI ;
--   - une échéance par facture (date d'échéance, montant, réglé, reste dû) ;
--   - lignes : factures clients reliées à leurs commandes (CCE type 3, commandes reprises par MIG_06) : les lignes des
--     commandes (article, poids, prix, montants, TVA), reliées à la ligne de commande ; autres factures : une ligne
--     par taux de TVA (« Ventes / Achats TVA x % ») et une ligne de port ; si le total HT des lignes diffère du HT
--     GESCOM (remise ou escompte de pied de facture, port…), une ligne « Écart facture GESCOM » pour la différence ;
--   - TVA : une ligne par taux (base et montant), total = TVA GESCOM ;
--   - avoirs : montants positifs (règle Axelor des avoirs) ;
--   - tiers par code GESCOM (client ou fournisseur selon TYPE_TIERS ; type absent ou erroné : client si le code
--     existe, sinon fournisseur ; code vide : par le nom ; introuvable : tiers « inconnu » archivé).
--   Restent dans l'archive gescom : FACT_BAS, règlements (REGL_HIST…), traites, affacturage, écritures comptables.
-- Prérequis : MIG_00 (archive avec FACT_SUIVI), MIG_02, MIG_06. Relançable : les factures reprises (GESCOM-FAC-…)
-- sont supprimées et recréées (refusé si un règlement Axelor y est rattaché).
-- =====================================================================
\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE mig_def ON COMMIT DROP AS
SELECT (SELECT id FROM base_company ORDER BY id LIMIT 1) AS societe,
       (SELECT id FROM base_currency WHERE codeiso = 'EUR' LIMIT 1) AS euro;

-- ---------- taux de TVA -> ligne de taxe (ventes / achats) ----------
CREATE TEMP TABLE mig_tva ON COMMIT DROP AS
SELECT x.taux, x.client, tl.id AS tax_line, t.code AS tax_code
FROM (VALUES (5.5, true, 'R2_C'), (20, true, 'N_C'), (10, true, 'R1_C'), (2.1, true, 'U_C'), (0, true, 'X_C'),
             (19.6, true, 'N_C'), (7, true, 'R1_C'),
             (5.5, false, 'R2_D'), (20, false, 'N_D'), (10, false, 'R1_D'), (2.1, false, 'U_D'), (0, false, 'X_D'),
             (19.6, false, 'N_D'), (7, false, 'R1_D')) AS x(taux, client, code)
JOIN account_tax t ON t.code = x.code
JOIN LATERAL (SELECT l.id FROM account_tax_line l WHERE l.tax = t.id ORDER BY abs(l.value - x.taux), l.id LIMIT 1) tl
  ON true;

-- ---------- tiers ----------
CREATE TEMP TABLE mig_client ON COMMIT DROP AS
SELECT DISTINCT ON (upper(partner_seq)) upper(partner_seq) AS code, id FROM base_partner
WHERE is_customer AND partner_seq IS NOT NULL ORDER BY upper(partner_seq), archived NULLS FIRST, id;
CREATE INDEX ON mig_client (code);
CREATE TEMP TABLE mig_fournisseur ON COMMIT DROP AS
SELECT DISTINCT ON (upper(btrim(f.refcpt))) upper(btrim(f.refcpt)) AS code, p.id
FROM gescom.fou f JOIN base_partner p ON p.import_id = 'GESCOM-FOU-' || btrim(f.focleunik)
WHERE gescom.txt(f.refcpt) IS NOT NULL ORDER BY upper(btrim(f.refcpt)), p.id;
CREATE INDEX ON mig_fournisseur (code);
CREATE TEMP TABLE mig_nom_fournisseur ON COMMIT DROP AS
SELECT DISTINCT ON (upper(btrim(name))) upper(btrim(name)) AS nom, id FROM base_partner
WHERE is_supplier AND name IS NOT NULL ORDER BY upper(btrim(name)), archived NULLS FIRST, id;
CREATE TEMP TABLE mig_mode ON COMMIT DROP AS
SELECT btrim(t.idtable) AS idtable, CASE btrim(t.codtab) WHEN 'MODRGTVIR' THEN 'VIR' WHEN 'MODRGTCHQ' THEN 'CHQ'
  WHEN 'MODRGTESP' THEN 'ESP' WHEN 'MODRGTCB' THEN 'CB' WHEN 'MODRGTPRE' THEN 'PRE' WHEN 'MODRGTLCR' THEN 'LCR'
  WHEN 'MODRGTTRT' THEN 'LCR' WHEN 'MODRGTTRD' THEN 'LCR' WHEN 'MODRGTBO' THEN 'LCR' ELSE 'OTH' END AS code,
  gescom.txt(t.codlib) AS libelle
FROM gescom.table_base t WHERE btrim(t.codtab) ~ '^MODRGT';

-- ---------- factures FACT_SUIVI ----------
CREATE TEMP TABLE mig_fs ON COMMIT DROP AS
SELECT btrim(s.idfact_suivi) AS cle, s.*,
  btrim(coalesce(s.type_tiers, '')) AS tt, upper(btrim(coalesce(s.type_fact, ''))) AS tf,
  gescom.txt(s.num_fact) AS num, upper(gescom.txt(s.ref_tiers)) AS ref,
  coalesce(gescom.dt(s.dat_fact), DATE '2021-01-01') AS d_fact,
  coalesce(gescom.dt(s.dat_ech), gescom.dt(s.dat_fact), DATE '2021-01-01') AS d_ech,
  gescom.dt(s.dat_dern_reglt) AS d_reglt,
  coalesce(gescom.num(s.mt_fact_ht), 0) AS ht, coalesce(gescom.num(s.mt_fact_tva), 0) AS tva,
  coalesce(gescom.num(s.mt_fact_ttc), 0) AS ttc, coalesce(gescom.num(s.mt_regle), 0) AS regle,
  coalesce(gescom.num(s.port_ht), 0) AS port,
  cl.id AS client_id, fo.id AS fourn_id, fn.id AS fourn_nom_id,
  NULL::boolean AS est_client, NULL::bigint AS partner, NULL::integer AS signe, NULL::bigint AS id,
  NULL::varchar AS invoice_id, NULL::bigint AS sale_order
FROM gescom.fact_suivi s
LEFT JOIN mig_client cl ON cl.code = upper(btrim(s.ref_tiers))
LEFT JOIN mig_fournisseur fo ON fo.code = upper(btrim(s.ref_tiers))
LEFT JOIN mig_nom_fournisseur fn ON gescom.txt(s.ref_tiers) IS NULL AND fn.nom = upper(btrim(s.nom_tiers));
CREATE INDEX ON mig_fs (cle);

-- client ou fournisseur
UPDATE mig_fs SET est_client = CASE
  WHEN tt = 'C' THEN true
  WHEN tt = 'F' THEN coalesce(fourn_id, fourn_nom_id) IS NULL AND client_id IS NOT NULL
  ELSE client_id IS NOT NULL END;
UPDATE mig_fs SET partner = CASE WHEN est_client THEN client_id ELSE coalesce(fourn_id, fourn_nom_id) END;
-- sinon : tout tiers de même code, puis de même nom
UPDATE mig_fs f SET partner = (SELECT p.id FROM base_partner p
  WHERE upper(p.partner_seq) = coalesce(f.ref, upper(gescom.txt(f.nom_tiers)))
     OR upper(btrim(p.name)) = upper(gescom.txt(f.nom_tiers))
  ORDER BY (upper(p.partner_seq) = coalesce(f.ref, '')) DESC, p.archived NULLS FIRST, p.id LIMIT 1)
WHERE f.partner IS NULL;

-- tiers introuvable : un tiers « inconnu » archivé par code / nom GESCOM
INSERT INTO base_partner (id, version, created_on, import_id, import_origin, partner_type_select, partner_seq, name,
  full_name, simple_full_name, is_supplier, is_customer, is_carrier, is_contact, is_prospect, is_employee, currency,
  archived)
SELECT nextval('base_partner_seq'), 0, now(), 'GESCOM-FAC-TIERS-' || x.code, 'GESCOM', 1, x.code, x.nom,
  x.code || ' - ' || x.nom, x.nom, NOT x.est_client, x.est_client, false, false, false, false,
  (SELECT euro FROM mig_def), true
FROM (SELECT DISTINCT ON (coalesce(ref, upper(gescom.txt(nom_tiers)), 'INCONNU'))
        coalesce(ref, upper(gescom.txt(nom_tiers)), 'INCONNU') AS code,
        coalesce(gescom.txt(nom_tiers), 'TIERS INCONNU') AS nom, est_client
      FROM mig_fs WHERE partner IS NULL ORDER BY 1, cle) x
WHERE NOT EXISTS (SELECT 1 FROM base_partner p WHERE p.import_id = 'GESCOM-FAC-TIERS-' || x.code);
UPDATE mig_fs f SET partner = p.id FROM base_partner p
WHERE f.partner IS NULL AND p.import_id = 'GESCOM-FAC-TIERS-' || coalesce(f.ref, upper(gescom.txt(f.nom_tiers)), 'INCONNU');

-- avoir : montants positifs dans Axelor
UPDATE mig_fs SET signe = CASE WHEN tf = 'A' THEN -1 ELSE 1 END;

-- n° de facture (unique par société)
UPDATE mig_fs SET invoice_id = CASE
  WHEN num IS NULL THEN 'GESCOM-' || cle
  WHEN est_client THEN num
  ELSE 'FF-' || coalesce(ref, 'X') || '-' || num END;
UPDATE mig_fs f SET invoice_id = f.invoice_id || '-' || f.cle
FROM (SELECT invoice_id FROM mig_fs GROUP BY 1 HAVING count(*) > 1) d WHERE d.invoice_id = f.invoice_id;

-- commandes de la facture (CCE type 3 -> commandes type 2 reprises par MIG_06) : n° de facture client unique
CREATE TEMP TABLE mig_lien ON COMMIT DROP AS
SELECT btrim(f.numfacture) AS num, s.id AS sale_order
FROM gescom.cce f
JOIN gescom.cce c ON btrim(c.idposition) = btrim(f.ncde) AND btrim(c.idposition) <> btrim(c.ncde)
  AND btrim(coalesce(c.type_facture, '')) <> '3'
JOIN sale_sale_order s ON s.import_id = 'GESCOM-CDE-' || btrim(c.ncde)
WHERE btrim(f.type_facture) = '3' AND gescom.txt(f.numfacture) IS NOT NULL;
CREATE INDEX ON mig_lien (num);
DELETE FROM mig_lien k WHERE k.num IN (SELECT num FROM mig_fs WHERE est_client AND num IS NOT NULL
                                       GROUP BY num HAVING count(*) > 1);
UPDATE mig_fs f SET sale_order = x.so
FROM (SELECT num, min(sale_order) AS so FROM mig_lien GROUP BY num HAVING count(*) = 1) x
WHERE f.est_client AND f.num = x.num;

-- ---------- suppression d'une reprise précédente ----------
CREATE TEMP TABLE mig_old ON COMMIT DROP AS SELECT id FROM account_invoice WHERE import_id LIKE 'GESCOM-FAC-%';
DELETE FROM account_invoice_line_tax_line_set s USING account_invoice_line l, mig_old o
WHERE s.account_invoice_line = l.id AND l.invoice = o.id;
DELETE FROM account_invoice_line l USING mig_old o WHERE l.invoice = o.id;
DELETE FROM account_invoice_line_tax t USING mig_old o WHERE t.invoice = o.id;
DELETE FROM account_invoice_term t USING mig_old o WHERE t.invoice = o.id;
DELETE FROM account_invoice i USING mig_old o WHERE i.id = o.id;

UPDATE mig_fs SET id = nextval('account_invoice_seq');

-- ---------- factures ----------
INSERT INTO account_invoice (id, version, created_on, import_id, import_origin, company, currency, partner,
  operation_type_select, operation_sub_type_select, status_select, invoice_id, supplier_invoice_nb, invoice_date,
  origin_date, due_date, next_due_date, payment_date, ex_tax_total, tax_total, in_tax_total, company_ex_tax_total,
  company_tax_total, company_in_tax_total, amount_paid, amount_remaining, company_in_tax_total_remaining,
  payment_progress, payment_mode, sale_order, in_ati, validated_date_time, ventilated_date_time, external_reference,
  note, archived, has_pending_payments, already_printed_ok, irrecoverable_status_select, discount_type_select)
SELECT f.id, 0, now(), 'GESCOM-FAC-' || f.cle, 'GESCOM', d.societe, d.euro, f.partner,
  CASE WHEN f.est_client THEN CASE WHEN f.tf = 'A' THEN 4 ELSE 3 END ELSE CASE WHEN f.tf = 'A' THEN 2 ELSE 1 END END,
  1, 3, f.invoice_id, CASE WHEN NOT f.est_client THEN f.num END, f.d_fact,
  f.d_fact, f.d_ech, CASE WHEN f.ttc - f.regle <> 0 THEN f.d_ech END,
  CASE WHEN f.ttc - f.regle = 0 THEN f.d_reglt END,
  f.signe * f.ht, f.signe * f.tva, f.signe * f.ttc, f.signe * f.ht, f.signe * f.tva, f.signe * f.ttc,
  f.signe * f.regle, f.signe * (f.ttc - f.regle), f.signe * (f.ttc - f.regle),
  CASE WHEN f.ttc = 0 THEN CASE WHEN f.regle = 0 THEN 100 ELSE 0 END
       ELSE greatest(0, least(100, round(100 * f.regle / f.ttc)))::int END,
  (SELECT pm.id FROM mig_mode m JOIN account_payment_mode pm
     ON pm.code = CASE WHEN f.est_client THEN 'ENC_' || m.code
                       ELSE 'DEC_' || CASE WHEN m.code = 'LCR' THEN 'OTH' ELSE m.code END END
   WHERE m.idtable = btrim(f.mode_reglt)),
  f.sale_order, false, f.d_fact::timestamp, f.d_fact::timestamp, f.num,
  concat_ws(E'\n',
    'Reprise GESCOM : ' || CASE f.tf WHEN 'A' THEN 'avoir' WHEN 'C' THEN 'acompte' ELSE 'facture' END
      || coalesce(' n° ' || f.num, '') || ' du ' || to_char(f.d_fact, 'DD/MM/YYYY')
      || ' (' || coalesce(gescom.txt(f.nom_tiers), '') || ')',
    'Règlement : ' || (SELECT m.libelle FROM mig_mode m WHERE m.idtable = btrim(f.mode_reglt)),
    'Réglé : ' || to_char(f.regle, 'FM999G999G990D00') || ' €'
      || coalesce(', dernier règlement le ' || to_char(f.d_reglt, 'DD/MM/YYYY'), ''),
    'Relevé n° ' || NULLIF(gescom.txt(f.num_releve), '0'),
    'Commercial : ' || gescom.txt(f.commercial),
    'Commandes : ' || (SELECT string_agg(s.sale_order_seq, ', ' ORDER BY s.sale_order_seq)
                       FROM mig_lien k JOIN sale_sale_order s ON s.id = k.sale_order
                       WHERE f.est_client AND k.num = f.num)),
  false, false, true, 0, 0
FROM mig_fs f, mig_def d;

-- ---------- échéance ----------
INSERT INTO account_invoice_term (id, version, created_on, import_id, invoice, company, currency, partner,
  payment_mode, sequence, name, percentage, due_date, origin_date, amount, company_amount, amount_paid,
  amount_remaining, company_amount_remaining, is_paid, is_customized, is_hold_back, apply_financial_discount,
  apply_financial_discount_on_payment_session, is_selected_on_payment_session, debt_recovery_blocking_ok,
  pfp_validate_status_select, origin, archived)
SELECT nextval('account_invoice_term_seq'), 0, now(), 'GESCOM-FAC-ECH-' || f.cle, i.id, i.company, i.currency,
  i.partner, i.payment_mode, 1, '1/1', 100, f.d_ech, f.d_fact, i.in_tax_total, i.in_tax_total, i.amount_paid,
  i.amount_remaining, i.amount_remaining, i.amount_remaining = 0, false, false, false, false, false, false, 0,
  i.invoice_id, false
FROM mig_fs f JOIN account_invoice i ON i.id = f.id;

-- ---------- lignes ----------
-- a) factures clients reliées à leurs commandes : lignes des commandes
CREATE TEMP TABLE mig_ligne ON COMMIT DROP AS
SELECT nextval('account_invoice_line_seq') AS id, f.id AS invoice, f.signe, f.est_client,
  row_number() OVER (PARTITION BY f.id ORDER BY s.sale_order_seq, l.sequence, l.id) AS seq,
  l.id AS sale_order_line, l.product, pr.code AS product_code, l.product_name, l.description, l.unit, l.type_select,
  l.qty, l.price, l.price_discounted, l.in_tax_price, l.ex_tax_total, l.in_tax_total,
  (SELECT min(ts.tax_line_set) FROM sale_sale_order_line_tax_line_set ts WHERE ts.sale_sale_order_line = l.id) AS tax_line,
  'GESCOM-FAC-L-' || f.cle || '-' || l.id AS import_id
FROM mig_fs f
JOIN mig_lien k ON f.est_client AND k.num = f.num
JOIN sale_sale_order s ON s.id = k.sale_order
JOIN sale_sale_order_line l ON l.sale_order = s.id
LEFT JOIN base_product pr ON pr.id = l.product;

-- b) autres factures : une ligne par taux de TVA, puis le port
INSERT INTO mig_ligne (id, invoice, signe, est_client, seq, product_name, qty, price, price_discounted, in_tax_price,
  ex_tax_total, in_tax_total, tax_line, type_select, import_id)
SELECT nextval('account_invoice_line_seq'), f.id, f.signe, f.est_client, x.k,
  CASE WHEN x.k = 9 THEN 'Port' ELSE CASE WHEN f.est_client THEN 'Ventes' ELSE 'Achats' END
    || ' TVA ' || replace(trim(trailing '.' FROM trim(trailing '0' FROM x.taux::text)), '.', ',') || ' %' END,
  1, x.base, x.base, round(x.base * (1 + x.taux / 100), 2), x.base, round(x.base * (1 + x.taux / 100), 2),
  t.tax_line, 0, 'GESCOM-FAC-L-' || f.cle || '-T' || x.k
FROM mig_fs f
CROSS JOIN LATERAL (VALUES
  (1, gescom.num(f.mt_ht_tauxtva), gescom.num(f.taux_tva)),
  (2, gescom.num(f.mt_ht_tauxtva_2), gescom.num(f.taux_tva_2)),
  (3, gescom.num(f.mt_ht_tauxtva_3), gescom.num(f.taux_tva_3)),
  (4, gescom.num(f.mt_ht_tauxtva_4), gescom.num(f.taux_tva_4)),
  (5, gescom.num(f.mt_ht_tauxtva_5), gescom.num(f.taux_tva_5)),
  (9, f.port, CASE WHEN f.port <> 0 THEN round(100 * coalesce(gescom.num(f.port_tva), 0) / f.port, 1) ELSE 0 END)
) AS x(k, base, taux)
LEFT JOIN mig_tva t ON t.client = f.est_client AND t.taux = coalesce(x.taux, 0)
WHERE coalesce(x.base, 0) <> 0
  AND NOT EXISTS (SELECT 1 FROM mig_ligne m WHERE m.invoice = f.id);

-- c) écart avec le HT GESCOM (remise, escompte de pied de facture…) ou facture sans ligne
INSERT INTO mig_ligne (id, invoice, signe, est_client, seq, product_name, qty, price, price_discounted, in_tax_price,
  ex_tax_total, in_tax_total, type_select, import_id)
SELECT nextval('account_invoice_line_seq'), f.id, f.signe, f.est_client, coalesce(x.nb, 0) + 1,
  CASE WHEN x.nb IS NULL THEN CASE f.tf WHEN 'C' THEN 'Acompte' WHEN 'A' THEN 'Avoir' ELSE 'Facture' END
    || ' GESCOM' || coalesce(' n° ' || f.num, '')
    ELSE 'Écart facture GESCOM (remise, escompte, port)' END,
  1, f.ht - coalesce(x.ht, 0), f.ht - coalesce(x.ht, 0), f.ht - coalesce(x.ht, 0), f.ht - coalesce(x.ht, 0),
  f.ht - coalesce(x.ht, 0), 0, 'GESCOM-FAC-L-' || f.cle || '-E'
FROM mig_fs f
LEFT JOIN (SELECT invoice, count(*) AS nb, sum(ex_tax_total) AS ht FROM mig_ligne GROUP BY invoice) x
  ON x.invoice = f.id
WHERE x.nb IS NULL OR abs(f.ht - x.ht) >= 0.005;

INSERT INTO account_invoice_line (id, version, created_on, import_id, invoice, sequence, product, product_code,
  product_name, name, description, unit, type_select, qty, price, price_discounted, in_tax_price, ex_tax_total,
  in_tax_total, company_ex_tax_total, company_in_tax_total, tax_rate, tax_code, sale_order_line, coefficient,
  discount_amount, discount_type_select, archived, is_hide_unit_amounts, is_show_total, fixed_assets)
SELECT m.id, 0, now(), m.import_id, m.invoice, m.seq, m.product, m.product_code, m.product_name,
  coalesce(m.product_name, m.product_code, 'Ligne'), m.description, m.unit, coalesce(m.type_select, 0),
  -- avoir : signe -1 sur les quantités et montants (lignes des commandes en négatif, montants GESCOM négatifs)
  m.signe * coalesce(m.qty, 0), coalesce(m.price, 0), coalesce(m.price_discounted, 0), coalesce(m.in_tax_price, 0),
  m.signe * coalesce(m.ex_tax_total, 0), m.signe * coalesce(m.in_tax_total, 0),
  m.signe * coalesce(m.ex_tax_total, 0), m.signe * coalesce(m.in_tax_total, 0),
  tl.value, tx.code, m.sale_order_line, 1, 0, 0, false, false, false, false
FROM mig_ligne m
LEFT JOIN account_tax_line tl ON tl.id = m.tax_line
LEFT JOIN account_tax tx ON tx.id = tl.tax;
INSERT INTO account_invoice_line_tax_line_set (account_invoice_line, tax_line_set)
SELECT id, tax_line FROM mig_ligne WHERE tax_line IS NOT NULL;

-- ---------- TVA : une ligne par taux, total = TVA GESCOM ----------
CREATE TEMP TABLE mig_taxe ON COMMIT DROP AS
SELECT f.id AS invoice, f.cle, f.signe, f.est_client, x.taux, sum(x.base) AS base,
  round(sum(x.base) * x.taux / 100, 2) AS tva,
  row_number() OVER (PARTITION BY f.id ORDER BY abs(sum(x.base)) DESC, x.taux) AS rang
FROM mig_fs f
CROSS JOIN LATERAL (VALUES
  (gescom.num(f.mt_ht_tauxtva), gescom.num(f.taux_tva)),
  (gescom.num(f.mt_ht_tauxtva_2), gescom.num(f.taux_tva_2)),
  (gescom.num(f.mt_ht_tauxtva_3), gescom.num(f.taux_tva_3)),
  (gescom.num(f.mt_ht_tauxtva_4), gescom.num(f.taux_tva_4)),
  (gescom.num(f.mt_ht_tauxtva_5), gescom.num(f.taux_tva_5))) AS x(base, taux)
WHERE coalesce(x.base, 0) <> 0
GROUP BY f.id, f.cle, f.signe, f.est_client, x.taux;
-- TVA sans détail par taux : un taux déduit (TVA / HT)
INSERT INTO mig_taxe (invoice, cle, signe, est_client, taux, base, tva, rang)
SELECT f.id, f.cle, f.signe, f.est_client,
  CASE WHEN f.ht <> 0 THEN (SELECT t.taux FROM mig_tva t WHERE t.client = f.est_client
                            ORDER BY abs(t.taux - 100 * f.tva / f.ht) LIMIT 1) ELSE 5.5 END,
  f.ht, f.tva, 1
FROM mig_fs f
WHERE f.tva <> 0 AND NOT EXISTS (SELECT 1 FROM mig_taxe t WHERE t.invoice = f.id);
-- arrondis : l'écart avec la TVA GESCOM sur le taux principal
UPDATE mig_taxe t SET tva = t.tva + f.tva - x.tva
FROM mig_fs f, (SELECT invoice, sum(tva) AS tva FROM mig_taxe GROUP BY invoice) x
WHERE t.rang = 1 AND f.id = t.invoice AND x.invoice = t.invoice AND x.tva <> f.tva;

INSERT INTO account_invoice_line_tax (id, version, created_on, import_id, invoice, tax_line, ex_tax_base, tax_total,
  in_tax_total, company_ex_tax_base, company_tax_total, company_in_tax_total, percentage_tax_total, coefficient,
  reverse_charged, vat_system_select, archived)
SELECT nextval('account_invoice_line_tax_seq'), 0, now(), 'GESCOM-FAC-TVA-' || t.cle || '-' || t.rang, t.invoice,
  tv.tax_line, t.signe * t.base, t.signe * t.tva, t.signe * (t.base + t.tva), t.signe * t.base, t.signe * t.tva,
  t.signe * (t.base + t.tva), t.signe * t.tva, 1, false, 0, false
FROM mig_taxe t
LEFT JOIN mig_tva tv ON tv.client = t.est_client AND tv.taux = t.taux;

-- ---------- contrôles ----------
SELECT CASE operation_type_select WHEN 1 THEN 'Factures fournisseurs' WHEN 2 THEN 'Avoirs fournisseurs'
         WHEN 3 THEN 'Factures clients' ELSE 'Avoirs clients' END AS type,
  count(*) AS factures, round(sum(in_tax_total), 2) AS ttc,
  count(*) FILTER (WHERE amount_remaining <> 0) AS non_soldees, round(sum(amount_remaining), 2) AS reste_du
FROM account_invoice WHERE import_id LIKE 'GESCOM-FAC-%' AND import_id NOT LIKE 'GESCOM-FAC-TIERS-%'
GROUP BY operation_type_select ORDER BY operation_type_select;
SELECT (SELECT count(*) FROM gescom.fact_suivi) AS fact_suivi,
  (SELECT count(*) FROM account_invoice WHERE import_id LIKE 'GESCOM-FAC-%') AS factures,
  (SELECT count(*) FROM account_invoice_line l JOIN account_invoice i ON i.id = l.invoice
   WHERE i.import_id LIKE 'GESCOM-FAC-%') AS lignes,
  (SELECT count(*) FROM account_invoice_line l JOIN account_invoice i ON i.id = l.invoice
   WHERE i.import_id LIKE 'GESCOM-FAC-%' AND l.sale_order_line IS NOT NULL) AS lignes_de_commande,
  (SELECT count(*) FROM account_invoice i WHERE i.import_id LIKE 'GESCOM-FAC-%'
     AND abs(i.ex_tax_total - (SELECT coalesce(sum(l.ex_tax_total), 0) FROM account_invoice_line l
                               WHERE l.invoice = i.id)) > 0.01) AS ht_lignes_differents,
  (SELECT count(*) FROM account_invoice i WHERE i.import_id LIKE 'GESCOM-FAC-%'
     AND abs(i.tax_total - (SELECT coalesce(sum(t.tax_total), 0) FROM account_invoice_line_tax t
                            WHERE t.invoice = i.id)) > 0.01) AS tva_differente,
  (SELECT count(*) FROM base_partner WHERE import_id LIKE 'GESCOM-FAC-TIERS-%') AS tiers_inconnus;

COMMIT;
