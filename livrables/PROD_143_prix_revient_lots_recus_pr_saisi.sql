-- PROD_143 : prix de revient des lots reçus restés à 0 quand le « Prix de revient U.V » était déjà
--   saisi sur la ligne de commande d'achat (recette, scénario achat, 24/12/2026).
--   Cas constaté en prod : arrivage 261201 (ACH0001, CABOMAR, USD) : PR U.V saisi 8,20 (le prix en $),
--   lot reçu avec un PR à 0. Règle appliquée (la même que le war corrigé, LvmePrixRevientService) :
--   PR/kg = prix d'achat en devise ÷ « Cours » de l'arrivage (sans cours : contre-valeur Axelor)
--           + frais d'approche au kg.
--   Ne touche pas aux arrivages repris de GESCOM ni à un PR réel déjà renseigné.
-- Relançable (ne fait rien la deuxième fois).

BEGIN;

-- Arrivage de démonstration 261201 : cours du dollar de l'exemple de recette (1,08), s'il n'a pas été saisi.
UPDATE stock_stock_move SET lvme_cours = 1.08, version = version + 1
 WHERE stock_move_seq = '261201' AND type_select = 3 AND coalesce(lvme_cours, 0) = 0;

CREATE TEMP TABLE lvme_pr_calc ON COMMIT DROP AS
SELECT sml.id AS sml_id, sml.tracking_number, pol.id AS pol_id,
       round(
         CASE
           WHEN po.currency IS NULL OR po.currency = c.currency THEN pol.ex_tax_total / pol.qty
           WHEN sm.lvme_cours > 0 THEN pol.ex_tax_total / pol.qty / sm.lvme_cours
           ELSE pol.company_ex_tax_total / pol.qty
         END
         + coalesce(nullif(sml.frais_approche_kg, 0), pol.frais_approche_kg, 0), 10) AS pr_kg,
       coalesce(sml.real_qty, sml.qty) AS qte
  FROM stock_stock_move_line sml
  JOIN stock_stock_move sm ON sm.id = sml.stock_move
  JOIN base_company c ON c.id = sm.company
  JOIN purchase_purchase_order_line pol ON pol.id = sml.purchase_order_line
  JOIN purchase_purchase_order po ON po.id = pol.purchase_order
 WHERE sm.type_select = 3 AND sm.status_select = 3 AND coalesce(sm.is_reversion, false) = false
   AND sm.import_id IS NULL
   AND coalesce(sml.prix_revient_reel, 0) = 0
   AND pol.qty > 0 AND pol.ex_tax_total > 0;

UPDATE stock_stock_move_line sml
   SET pr_kg = x.pr_kg, prix_revient_reel = x.pr_kg, montant_reel = round(x.qte * x.pr_kg, 4),
       version = sml.version + 1
  FROM lvme_pr_calc x WHERE sml.id = x.sml_id;

UPDATE stock_tracking_number t
   SET prix_revient_reel = x.pr_kg, version = t.version + 1
  FROM lvme_pr_calc x
 WHERE t.id = x.tracking_number AND coalesce(t.prix_revient_reel, 0) = 0;

UPDATE purchase_purchase_order_line pol
   SET pr_kg = x.pr_kg, prix_revient_reel = x.pr_kg, montant_reel = round(pol.qty * x.pr_kg, 4),
       version = pol.version + 1
  FROM lvme_pr_calc x
 WHERE pol.id = x.pol_id AND coalesce(pol.prix_revient_reel, 0) = 0;

SELECT count(*) AS lignes_calculees, min(pr_kg) AS pr_min, max(pr_kg) AS pr_max FROM lvme_pr_calc;

COMMIT;

-- Contrôle : PR du lot de l'arrivage 261201 (attendu 7,98 avec 8,20 $ / 1,08 + 0,39)
--   et arrivages reçus dans LVME encore sans PR (attendu 0).
SELECT t.tracking_number_seq AS lot, round(t.prix_revient_reel, 2) AS pr_lot
  FROM stock_stock_move_line sml JOIN stock_stock_move sm ON sm.id = sml.stock_move
  JOIN stock_tracking_number t ON t.id = sml.tracking_number
 WHERE sm.stock_move_seq = '261201';
SELECT count(*) AS lignes_sans_pr
  FROM stock_stock_move_line sml JOIN stock_stock_move sm ON sm.id = sml.stock_move
 WHERE sm.type_select = 3 AND sm.status_select = 3 AND coalesce(sm.is_reversion, false) = false
   AND sm.import_id IS NULL AND sml.purchase_order_line IS NOT NULL
   AND coalesce(sml.prix_revient_reel, 0) = 0;
