-- =====================================================================
-- MIGRATION GESCOM — étape 16 : commandes clients en cours (tables BL_ENTETE / BL_LIGNE, extraction du 18/09/2026)
--   BL_ENTETE / BL_LIGNE : commandes de la « Fiche Commande client » GESCOM pas encore passées en BL / pré-facture
--   (celles déjà passées sont dans CCE / CCD, MIG_06) : 222 commandes, 1 470 lignes, dont les réservations et contrats
--   (case Réservation, ETAT_CDE = 1) ; 292 lignes de BL_LIGNE sans commande (en-tête supprimé dans GESCOM, surtout des
--   lignes de texte) restent dans l'archive. Décision du 14/11/2026 : tout reprendre comme dans GESCOM, au statut
--   « Commande confirmée » (elles réservent déjà les colis des lots dans GESCOM).
--   Reprise :
--   - une commande client « Commande confirmée », non livrée, non facturée, par commande GESCOM : n° de commande GESCOM
--     (IDAGENCE, ex. 26090221), client, commercial, date de livraison, référence client (REFCDE), « Commentaire »
--     de la fiche (COMM1 / COMM2), adresse de livraison, conditions et mode de paiement, transporteur, Port payé,
--     % RFA, % commission, coût du port au kg, % frais de congélation, remise ; Réservation cochée si ETAT_CDE = 1 ;
--     autres informations GESCOM en description : contact, téléphone, e-mail, saisie par, commande web, poids brut,
--     colis, port, acompte, escompte ;
--   - ses lignes : article, ou texte (référence LIBRE, ligne de titre) ; quantité commandée, colis, poids colis,
--     poids, prix de vente, prix net, remise, montant HT, prix de revient, taux commission / RFA, fournisseur ; lot et
--     arrivage de la ligne ; TVA du client GESCOM (IMPUT_TVA : 5,5 % ; Corse 2,1 % ; exonéré 0 %) ;
--   - un BL prévu (non réalisé) par commande, comme à la confirmation d'une commande LVME : lignes d'article avec leur
--     lot, du frigo du lot vers LIVRAISON CLIENT ; ses colis comptent dans « Colis Rsv » / « Colis Cdés » des lots et
--     le disponible. Le stock N'EST PAS modifié (il est déjà celui de GESCOM, MIG_05) ;
--   - marge avec la formule LVME inchangée (comme MIG_06) : montant HT - P.R. Net x qté.
--   Montant des lignes = quantité commandée x prix net, comme GESCOM (MONTV n'est pas tenu à jour). Total HT des
--   commandes : 5 535 836 € (5 533 456 € dans les en-têtes GESCOM) : 196 commandes identiques ; 15 avec une remise
--   facture (% Rem/Fact., reprise dans « Remise/Fact. ») : le total GESCOM est après remise, le total LVME avant (la
--   remise s'applique à la facture) ; 11 dont le total d'en-tête GESCOM n'a pas été recalculé après une modification
--   des quantités (réservations entamées, ex. CORSE MAREE 23010125 ; RELAIS D'OR IDF 26090210) ou arrondi de remise.
-- Prérequis : MIG_00 (archive avec BL_ENTETE / BL_LIGNE), MIG_01 à MIG_06, MIG_10. Relançable : les commandes déjà
-- reprises (même clé GESCOM) ne sont pas recréées ; leur commentaire, leur description et « Port payé » sont remis à
-- jour (correction du 14/11/2026 : le commentaire GESCOM dans « Commentaire »).
-- =====================================================================
\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE mig_def ON COMMIT DROP AS
SELECT (SELECT id FROM base_company ORDER BY id LIMIT 1) AS societe,
       (SELECT id FROM base_currency WHERE codeiso = 'EUR' LIMIT 1) AS euro,
       (SELECT customer_virtual_stock_location FROM stock_stock_config ORDER BY id LIMIT 1) AS client_loc,
       (SELECT id FROM stock_stock_location WHERE type_select = 1 AND upper(name) = 'FRIGO' ORDER BY id LIMIT 1) AS frigo_defaut,
       (SELECT tl.id FROM account_tax_line tl JOIN account_tax t ON t.id = tl.tax WHERE t.code = 'R2_C' ORDER BY tl.id LIMIT 1) AS tva55,
       (SELECT tl.id FROM account_tax_line tl JOIN account_tax t ON t.id = tl.tax WHERE t.code = 'U_C' ORDER BY tl.id LIMIT 1) AS tva21,
       (SELECT tl.id FROM account_tax_line tl JOIN account_tax t ON t.id = tl.tax WHERE t.code = 'N_C' AND tl.end_date IS NULL ORDER BY tl.id LIMIT 1) AS tva20,
       (SELECT tl.id FROM account_tax_line tl JOIN account_tax t ON t.id = tl.tax WHERE t.code = 'X_C' ORDER BY tl.id LIMIT 1) AS tva0;

-- ---------- correspondances (comme MIG_06) ----------
CREATE TEMP TABLE mig_article ON COMMIT DROP AS
SELECT DISTINCT ON (upper(code)) upper(code) AS ref, id, unit, name FROM base_product
WHERE code IS NOT NULL ORDER BY upper(code), (import_origin = 'GESCOM') DESC, id;
CREATE INDEX ON mig_article (ref);
CREATE TEMP TABLE mig_unite ON COMMIT DROP AS
SELECT DISTINCT ON (upper(btrim(name))) upper(btrim(name)) AS code, id FROM base_unit ORDER BY upper(btrim(name)), id;
CREATE TEMP TABLE mig_client ON COMMIT DROP AS
SELECT substr(import_id, 12) AS cle, id, name, partner_seq, main_address FROM base_partner
WHERE import_id LIKE 'GESCOM-CLI-%';
CREATE INDEX ON mig_client (cle);
CREATE TEMP TABLE mig_client_code ON COMMIT DROP AS
SELECT DISTINCT ON (upper(partner_seq)) upper(partner_seq) AS code, id FROM base_partner
WHERE is_customer AND partner_seq IS NOT NULL ORDER BY upper(partner_seq), id;
CREATE TEMP TABLE mig_commercial ON COMMIT DROP AS
SELECT substr(import_id, 12) AS code, id FROM auth_user WHERE import_id LIKE 'GESCOM-COM-%';
CREATE TEMP TABLE mig_condition ON COMMIT DROP AS
SELECT btrim(t.idtable) AS idtable, c.id
FROM gescom.table_base t JOIN account_payment_condition c ON c.code = btrim(t.codtab)
WHERE btrim(t.codtab) ~ '^RGT';
CREATE TEMP TABLE mig_mode ON COMMIT DROP AS
SELECT btrim(t.idtable) AS idtable,
  (SELECT id FROM account_payment_mode WHERE code = 'ENC_' || CASE btrim(t.codtab) WHEN 'MODRGTVIR' THEN 'VIR'
     WHEN 'MODRGTCHQ' THEN 'CHQ' WHEN 'MODRGTESP' THEN 'ESP' WHEN 'MODRGTCB' THEN 'CB' WHEN 'MODRGTTRT' THEN 'LCR'
     WHEN 'MODRGTTRD' THEN 'LCR' WHEN 'MODRGTBO' THEN 'LCR' ELSE 'OTH' END) AS encaissement
FROM gescom.table_base t
WHERE btrim(t.codtab) ~ '^MODRGT';
CREATE TEMP TABLE mig_transporteur ON COMMIT DROP AS
SELECT substr(import_id, 12) AS cle, id FROM base_partner WHERE import_id LIKE 'GESCOM-TRA-%';
CREATE TEMP TABLE mig_fournisseur ON COMMIT DROP AS
SELECT DISTINCT ON (upper(btrim(f.refcpt))) upper(btrim(f.refcpt)) AS code, p.id
FROM gescom.fou f JOIN base_partner p ON p.import_id = 'GESCOM-FOU-' || btrim(f.focleunik)
WHERE gescom.txt(f.refcpt) IS NOT NULL ORDER BY upper(btrim(f.refcpt)), p.id;
CREATE INDEX ON mig_fournisseur (code);
-- lots : n° de lot GESCOM + n° de l'arrivage d'origine
CREATE TEMP TABLE mig_lot ON COMMIT DROP AS
SELECT t.id, upper(btrim(t.lvme_numero_base)) AS lot, t.product, m.stock_move_seq AS arrivage,
  coalesce((SELECT l.details_stock_location FROM stock_stock_location_line l JOIN stock_stock_location s
             ON s.id = l.details_stock_location AND s.type_select = 1
            WHERE l.tracking_number = t.id ORDER BY abs(l.current_qty) DESC LIMIT 1), ml.to_stock_location) AS frigo
FROM stock_tracking_number t
LEFT JOIN stock_stock_move_line ml ON ml.id = t.origin_stock_move_line
LEFT JOIN stock_stock_move m ON m.id = ml.stock_move
WHERE t.lvme_numero_base IS NOT NULL;
CREATE INDEX ON mig_lot (lot, product);

-- ---------- commandes en cours ----------
CREATE TEMP TABLE mig_cde ON COMMIT DROP AS
SELECT btrim(e.idbl_entete) AS cle, coalesce(gescom.txt(e.idagence), 'CEC' || btrim(e.idbl_entete)) AS num, e.*,
  coalesce(cl.id, cc.id) AS client, co.id AS commercial_id, cnd.id AS condition_id, md.encaissement AS mode_id,
  tr.id AS transporteur_id,
  coalesce(gescom.dt(e.date_liv), gescom.dt(e.date_arrivage), DATE '2026-09-18') AS date_liv_cde,
  coalesce(gescom.dt(e.date_arrivage), gescom.dt(e.date_liv), DATE '2026-09-18') AS date_cde,
  -- TVA du client (IMPUT_TVA, article alimentaire : code produit 4)
  coalesce((SELECT gescom.num(i.taux_tva) FROM gescom.imput_tva i
            WHERE btrim(i.tva_client) = btrim(e.tva) AND btrim(i.tva_produit) = '4' LIMIT 1), 5.5) AS taux_tva,
  btrim(coalesce(e.etat_cde, '')) = '1' AS reservation,
  -- « Commentaire » de la fiche commande (note interne LVME)
  NULLIF(concat_ws(E'\n', gescom.txt(e.comm1), gescom.txt(e.comm2)), '') AS commentaire,
  NULLIF(concat_ws(E'\n',
    'Contact : ' || gescom.txt(e.nomresp), 'Tél. : ' || gescom.txt(e.tel), 'Portable : ' || gescom.txt(e.portable),
    'E-mail : ' || gescom.txt(e.ademail), 'Saisie par : ' || gescom.txt(e.gestionnaire),
    CASE WHEN btrim(e.cde_web) = '1' THEN 'Commande web' END,
    CASE WHEN btrim(e.affacturage) = '1' THEN 'Affacturage' END,
    'Colis : ' || NULLIF(gescom.num(e.nb_colis), 0), 'Poids brut : ' || NULLIF(gescom.num(e.poidsb), 0),
    'Port : ' || NULLIF(gescom.num(e.port), 0), CASE WHEN btrim(e.port_paye) = '1' THEN 'Port payé' END,
    'Acompte : ' || NULLIF(gescom.num(e.acompte), 0), 'Escompte : ' || NULLIF(gescom.num(e.escompte), 0) || ' %',
    -- transporteur absent de la table TRANSPORTEUR GESCOM (n° 50, 61, 64 : supprimés) : son n° dans la note
    CASE WHEN tr.id IS NULL AND btrim(coalesce(e.notransporteur, '0')) NOT IN ('', '0')
         THEN 'Transporteur GESCOM n° ' || btrim(e.notransporteur) || ' (absent de la table des transporteurs)' END,
    'Commande GESCOM en cours (BL_ENTETE ' || btrim(e.idbl_entete) || ')'), '') AS note_interne,
  (SELECT s.id FROM sale_sale_order s WHERE s.import_id = 'GESCOM-CEC-' || btrim(e.idbl_entete)) AS id,
  NULL::bigint AS bl_id
FROM gescom.bl_entete e
LEFT JOIN mig_client cl ON cl.cle = btrim(e.clcleunik)
LEFT JOIN mig_client_code cc ON cc.code = upper(btrim(e.refcpte))
LEFT JOIN mig_commercial co ON co.code = btrim(e.commercial)
LEFT JOIN mig_condition cnd ON cnd.idtable = btrim(e.modregt)
LEFT JOIN mig_mode md ON md.idtable = btrim(e.regl1)
LEFT JOIN mig_transporteur tr ON tr.cle = btrim(e.notransporteur);
ALTER TABLE mig_cde ADD COLUMN nouveau boolean;
UPDATE mig_cde SET nouveau = (id IS NULL);
UPDATE mig_cde SET id = nextval('sale_sale_order_seq') WHERE id IS NULL;
CREATE INDEX ON mig_cde (cle);

-- commandes déjà reprises : commentaire, description et Port payé comme pour les nouvelles
UPDATE sale_sale_order s SET internal_note = m.commentaire, description = m.note_interne,
  port_paye = btrim(coalesce(m.port_paye, '0')) = '1', version = s.version + 1
FROM mig_cde m
WHERE s.id = m.id AND NOT m.nouveau AND (s.internal_note IS DISTINCT FROM m.commentaire
  OR s.description IS DISTINCT FROM m.note_interne
  OR s.port_paye IS DISTINCT FROM (btrim(coalesce(m.port_paye, '0')) = '1'));

-- ---------- lignes ----------
CREATE TEMP TABLE mig_ligne ON COMMIT DROP AS
SELECT l.*, m.id AS commande, m.date_liv_cde, m.taux_tva, m.num,
  -- texte : référence LIBRE (TYPEART 3) ; les autres lignes sont des articles (TYPEART 1, ou 3 avec un code article)
  CASE WHEN upper(btrim(coalesce(l.ref, ''))) IN ('', 'LIBRE') THEN '3' ELSE '1' END AS genre,
  CASE WHEN upper(btrim(coalesce(l.ref, ''))) NOT IN ('', 'LIBRE') THEN a.id END AS article,
  coalesce(u.id, a.unit) AS unite_id,
  coalesce(gescom.num(l.qte_cdee), 0) AS qte,
  coalesce(gescom.num(l.prixvte), 0) AS prix_brut,
  coalesce(NULLIF(gescom.num(l.pvente), 0), gescom.num(l.prixvte), 0) AS prix_net,
  -- montant HT = quantité commandée x prix net, comme le total de la commande GESCOM (MONTV n'est pas recalculé
  -- quand la quantité d'une réservation change)
  CASE WHEN upper(btrim(coalesce(l.ref, ''))) IN ('', 'LIBRE') THEN 0
       ELSE round(coalesce(gescom.num(l.qte_cdee), 0)
                  * coalesce(NULLIF(gescom.num(l.pvente), 0), gescom.num(l.prixvte), 0), 2) END AS montant,
  fo.id AS fournisseur_id,
  row_number() OVER (PARTITION BY m.id ORDER BY gescom.num(l.idbl_lignes)) AS rang,
  nextval('sale_sale_order_line_seq') AS ligne_id
FROM gescom.bl_ligne l
JOIN mig_cde m ON m.cle = btrim(l.idbl_entete)
LEFT JOIN mig_article a ON a.ref = upper(btrim(l.ref))
LEFT JOIN mig_unite u ON u.code = upper(btrim(l.unite))
LEFT JOIN mig_fournisseur fo ON fo.code = upper(btrim(l.fou_cod))
WHERE m.nouveau;
CREATE INDEX ON mig_ligne (commande);
ALTER TABLE mig_ligne ADD COLUMN lot_id bigint, ADD COLUMN frigo bigint;
UPDATE mig_ligne g SET lot_id = x.id, frigo = x.frigo
FROM (SELECT DISTINCT ON (g2.ligne_id) g2.ligne_id, t.id, t.frigo
      FROM mig_ligne g2 JOIN mig_lot t ON t.lot = upper(btrim(g2.lot)) AND t.product = g2.article
      WHERE g2.article IS NOT NULL AND gescom.txt(g2.lot) IS NOT NULL
      ORDER BY g2.ligne_id, (t.arrivage = btrim(g2.arr_num)) DESC NULLS LAST, t.id) x
WHERE g.ligne_id = x.ligne_id;

-- ---------- commandes clients ----------
INSERT INTO sale_sale_order (id, version, created_on, import_id, import_origin, sale_order_seq, full_name, company,
  client_partner, invoiced_partner, delivered_partner, currency, status_select, sale_order_type_select, creation_date,
  order_date, confirmation_date_time, estimated_delivery_date, ex_tax_total, company_ex_tax_total, tax_total,
  in_tax_total, external_reference, port_paye, description, delivery_address_str, commercial, delivery_state,
  invoicing_state, template, in_ati, version_number, amount_invoiced, advance_total, discount_amount,
  price_before_global_discount, oneoff_sale, order_being_edited, manual_unblock, payment_condition, payment_mode,
  carrier_partner, tauxrfa, taux_commission, cout_port_kg, lvme_frais_congelation, remise_facture, internal_note,
  number_of_periods, is_reservation, main_invoicing_address)
SELECT m.id, 0, now(), 'GESCOM-CEC-' || m.cle, 'GESCOM', m.num, m.num || ' - ' || coalesce(gescom.txt(m.libelle), ''),
  d.societe, m.client, m.client, m.client, d.euro, 3, 1, m.date_cde, m.date_cde, m.date_cde::timestamp, m.date_liv_cde,
  x.ht, x.ht, x.tva, x.ht + x.tva,
  gescom.txt(m.refcde), btrim(coalesce(m.port_paye, '0')) = '1', m.note_interne,
  NULLIF(concat_ws(E'\n', gescom.txt(m.libelle), gescom.txt(m.adr1), gescom.txt(m.adr2), gescom.txt(m.adr3),
    NULLIF(concat_ws(' ', gescom.txt(m.codp), gescom.txt(m.ville)), '')), ''),
  m.commercial_id, 1, 1, false, false, 1, 0, 0, 0, x.ht, false, false, false,
  m.condition_id, m.mode_id, m.transporteur_id, NULLIF(gescom.num(m.pourc_rfa), 0),
  coalesce(NULLIF(gescom.num(m.pourc_comm), 0), NULLIF(gescom.num(m.pourc_commiss), 0)),
  NULLIF(gescom.num(m.cout_port), 0), NULLIF(gescom.num(m.pourc_congelateur), 0), NULLIF(gescom.num(m.remmax), 0),
  m.commentaire, 1, m.reservation, (SELECT main_address FROM base_partner WHERE id = m.client)
FROM mig_cde m CROSS JOIN mig_def d
CROSS JOIN LATERAL (SELECT coalesce(sum(g.montant), 0) AS ht,
                           coalesce(round(sum(g.montant * g.taux_tva / 100), 2), 0) AS tva
                    FROM mig_ligne g WHERE g.commande = m.id AND g.genre <> '3') x
WHERE m.nouveau;

ANALYZE sale_sale_order;
INSERT INTO sale_sale_order_line (id, version, created_on, import_id, import_origin, sale_order, sequence, type_select,
  product, product_name, unit, qty, delivered_qty, price, price_discounted, in_tax_price, ex_tax_total,
  company_ex_tax_total, in_tax_total, company_in_tax_total, discount_type_select, discount_amount, nb_colis,
  poids_par_colis, poids_total_net, prix_revient, prix_revient_net, taux_commission, tauxrfa, delivery_state,
  invoicing_state, invoiced, amount_invoiced, estimated_delivery_date, full_name, supplier_partner)
SELECT g.ligne_id, 0, now(), 'GESCOM-CECL-' || btrim(g.idbl_lignes), 'GESCOM', g.commande, g.rang,
  CASE WHEN g.genre = '3' THEN 1 ELSE 0 END, g.article,
  coalesce(gescom.txt(g.desi), (SELECT name FROM base_product WHERE id = g.article), gescom.txt(g.ref), 'Ligne'),
  g.unite_id, CASE WHEN g.genre = '3' THEN 0 ELSE g.qte END, 0, g.prix_brut, g.prix_net,
  round(g.prix_net * (1 + g.taux_tva / 100), 4), g.montant, g.montant,
  round(g.montant * (1 + g.taux_tva / 100), 2), round(g.montant * (1 + g.taux_tva / 100), 2),
  CASE WHEN coalesce(gescom.num(g.remmax), 0) <> 0 THEN 1 ELSE 0 END, coalesce(gescom.num(g.remmax), 0),
  gescom.num(g.nbcolis), gescom.num(g.pdscolis), gescom.num(g.poidsb),
  NULLIF(gescom.num(g.prix), 0), NULLIF(gescom.num(g.prix), 0),
  gescom.num(g.taux_comm), gescom.num(g.remise_rfa), CASE WHEN g.article IS NOT NULL THEN 1 END,
  CASE WHEN g.article IS NOT NULL THEN 1 END, false, 0, g.date_liv_cde,
  left(g.rang || ' - ' || coalesce(gescom.txt(g.desi), gescom.txt(g.ref), ''), 255), g.fournisseur_id
FROM mig_ligne g;

INSERT INTO sale_sale_order_line_tax_line_set (sale_sale_order_line, tax_line_set)
SELECT g.ligne_id, CASE WHEN g.taux_tva = 5.5 THEN d.tva55 WHEN g.taux_tva = 2.1 THEN d.tva21
                        WHEN g.taux_tva = 20 THEN d.tva20 ELSE d.tva0 END
FROM mig_ligne g CROSS JOIN mig_def d
WHERE g.genre <> '3'
  AND CASE WHEN g.taux_tva = 5.5 THEN d.tva55 WHEN g.taux_tva = 2.1 THEN d.tva21
           WHEN g.taux_tva = 20 THEN d.tva20 ELSE d.tva0 END IS NOT NULL;

-- lot de la ligne de commande
ANALYZE sale_sale_order_line;
INSERT INTO supplychain_sale_order_line_lot (id, version, created_on, import_id, import_origin, sale_order_line,
  tracking_number, lot_fournisseur, qty_to_ship, available_qty, perishable_expiration_date)
SELECT nextval('supplychain_sale_order_line_lot_seq'), 0, now(), 'GESCOM-CECLOT-' || btrim(g.idbl_lignes), 'GESCOM',
  g.ligne_id, g.lot_id, t.lot_fournisseur, g.qte, 0, t.perishable_expiration_date
FROM mig_ligne g JOIN stock_tracking_number t ON t.id = g.lot_id;

-- ---------- BL prévus (non réalisés : le stock est déjà celui de GESCOM) ----------
UPDATE mig_cde m SET bl_id = nextval('stock_stock_move_seq')
WHERE m.nouveau AND EXISTS (SELECT 1 FROM mig_ligne g WHERE g.commande = m.id AND g.article IS NOT NULL AND g.qte <> 0);
INSERT INTO stock_stock_move (id, version, created_on, import_id, import_origin, stock_move_seq, name, origin, company,
  partner, type_select, status_select, estimated_date, from_stock_location, to_stock_location, ex_tax_total,
  nb_colis_total, poids_total, note, filter_on_available_products, availability_request, cut_off_move_generated,
  fully_spread_over_logistical_forms_flag, group_products_on_printings, invoice_blocking, is_cession,
  is_conformity_certif_signed, is_ispm_required, is_needing_conformity_certificate, is_reversion, is_with_backorder,
  is_with_return_surplus, lvme_bl_flottant, picking_is_edited, planned_stock_move_automatic_mail,
  real_stock_move_automatic_mail)
SELECT m.bl_id, 0, now(), 'GESCOM-CECBL-' || m.cle, 'GESCOM', 'BL' || m.num,
  'BL' || m.num || ' - ' || coalesce((SELECT partner_seq || ' - ' || name FROM base_partner WHERE id = m.client), ''), m.num,
  d.societe, m.client, 2, 2, m.date_liv_cde,
  coalesce((SELECT g.frigo FROM mig_ligne g WHERE g.commande = m.id AND g.frigo IS NOT NULL ORDER BY g.rang LIMIT 1),
           d.frigo_defaut), d.client_loc,
  (SELECT sum(g.montant) FROM mig_ligne g WHERE g.commande = m.id AND g.article IS NOT NULL),
  (SELECT sum(coalesce(gescom.num(g.nbcolis), 0)) FROM mig_ligne g WHERE g.commande = m.id AND g.article IS NOT NULL),
  (SELECT sum(g.qte) FROM mig_ligne g WHERE g.commande = m.id AND g.article IS NOT NULL),
  'BL prévu repris de GESCOM (commande en cours)',
  true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false
FROM mig_cde m CROSS JOIN mig_def d
WHERE m.bl_id IS NOT NULL;
INSERT INTO stock_stock_move_sale_order_set (stock_stock_move, sale_order_set)
SELECT bl_id, id FROM mig_cde WHERE bl_id IS NOT NULL;

ANALYZE stock_stock_move;
INSERT INTO stock_stock_move_line (id, version, created_on, import_id, import_origin, stock_move, sequence, name, product,
  product_name, product_type_select, unit, qty, real_qty, unit_price_untaxed, unit_price_taxed,
  company_unit_price_untaxed, tracking_number, from_stock_location, to_stock_location, sale_order_line, nb_colis,
  poids_par_colis, poids_total_net, conformity_select, is_qty_requested, is_real_qty_modified_by_user, line_type_select,
  qty_invoiced, requested_reserved_qty, reserved_qty, shipped_qty)
SELECT nextval('stock_stock_move_line_seq'), 0, now(), 'GESCOM-CECBLL-' || btrim(g.idbl_lignes), 'GESCOM', m.bl_id,
  g.rang, m.num || '-' || g.rang, g.article, (SELECT name FROM base_product WHERE id = g.article), 'storable',
  g.unite_id, g.qte, g.qte, g.prix_net, round(g.prix_net * (1 + g.taux_tva / 100), 4), g.prix_net, g.lot_id,
  coalesce(g.frigo, d.frigo_defaut), d.client_loc, g.ligne_id, gescom.num(g.nbcolis), gescom.num(g.pdscolis),
  gescom.num(g.poidsb), 0, false, false, 0, 0, 0, 0, 0
FROM mig_ligne g JOIN mig_cde m ON m.id = g.commande CROSS JOIN mig_def d
WHERE m.bl_id IS NOT NULL AND g.article IS NOT NULL AND g.qte <> 0;

-- ---------- marge : formule LVME inchangée (comme MIG_06) : marge ligne = total HT - P.R. Net x qté ----------
UPDATE sale_sale_order_line l SET sub_total_cost_price = x.cout, sub_total_gross_margin = x.marge,
  sub_margin_rate = CASE WHEN coalesce(l.ex_tax_total, 0) <> 0 THEN round(x.marge * 100 / l.ex_tax_total, 2) ELSE 0 END,
  sub_total_markup = CASE WHEN x.cout <> 0 THEN round(x.marge * 100 / x.cout, 2) ELSE 0 END
FROM (SELECT id, round(coalesce(prix_revient_net, 0) * coalesce(qty, 0), 2) AS cout,
             round(coalesce(ex_tax_total, 0) - round(coalesce(prix_revient_net, 0) * coalesce(qty, 0), 2), 2) AS marge
      FROM sale_sale_order_line WHERE import_id LIKE 'GESCOM-CECL-%') x
WHERE l.id = x.id AND l.sub_total_gross_margin IS DISTINCT FROM x.marge;
UPDATE sale_sale_order s SET accounted_revenue = x.ca, total_cost_price = x.cout, total_gross_margin = x.marge,
  margin_rate = CASE WHEN x.ca <> 0 THEN round(x.marge * 100 / x.ca, 2) ELSE 0 END,
  markup = CASE WHEN x.cout <> 0 THEN round(x.marge * 100 / x.cout, 2) ELSE 0 END
FROM (SELECT sale_order, sum(coalesce(company_ex_tax_total, 0)) AS ca,
             sum(round(coalesce(prix_revient_net, 0) * coalesce(qty, 0), 2)) AS cout,
             sum(coalesce(sub_total_gross_margin, 0)) AS marge
      FROM sale_sale_order_line WHERE import_id LIKE 'GESCOM-CECL-%' GROUP BY sale_order) x
WHERE s.id = x.sale_order AND s.import_id LIKE 'GESCOM-CEC-%' AND s.total_gross_margin IS DISTINCT FROM x.marge;

-- mode de facturation « Standard » : sans lui, Axelor ne reprend pas la ligne sur la facture (PROD_126)
UPDATE sale_sale_order_line SET invoicing_mode_select = 1
 WHERE import_id LIKE 'GESCOM-CECL-%' AND invoicing_mode_select IS DISTINCT FROM 1;

COMMIT;

-- ---------- contrôle ----------
SELECT (SELECT count(*) FROM gescom.bl_entete) AS commandes_gescom,
       (SELECT count(*) FROM sale_sale_order WHERE import_id LIKE 'GESCOM-CEC-%') AS commandes_axelor,
       (SELECT count(*) FROM sale_sale_order WHERE import_id LIKE 'GESCOM-CEC-%' AND is_reservation) AS reservations,
       (SELECT count(*) FROM gescom.bl_ligne l JOIN gescom.bl_entete e ON btrim(e.idbl_entete) = btrim(l.idbl_entete))
         AS lignes_gescom,
       (SELECT count(*) FROM sale_sale_order_line WHERE import_id LIKE 'GESCOM-CECL-%') AS lignes_axelor,
       (SELECT count(*) FROM supplychain_sale_order_line_lot WHERE import_id LIKE 'GESCOM-CECLOT-%') AS lignes_avec_lot,
       (SELECT count(*) FROM stock_stock_move WHERE import_id LIKE 'GESCOM-CECBL-%' AND status_select = 2) AS bl_prevus,
       (SELECT round(sum(gescom.num(total_vente))) FROM gescom.bl_entete) AS montant_gescom,
       (SELECT round(sum(ex_tax_total)) FROM sale_sale_order WHERE import_id LIKE 'GESCOM-CEC-%') AS montant_axelor;
