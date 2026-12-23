-- PROD_140 : prix de revient des lots reçus dans LVME restés à 0 (recette, scénario achat, 23/12/2026)
--   À la « Saisie Réel » d'un arrivage, LVME calcule maintenant le PR du lot (code du war :
--   LvmePrixRevientService) : prix d'achat converti en € par unité de stock (prix en devise ÷ « Cours »
--   saisi sur l'arrivage ; sans cours, contre-valeur Axelor) + frais d'approche au kg.
--   Ce script applique la même règle, une seule fois, aux lots déjà reçus avant ce code (PR vide ou 0).
--   Ne touche pas aux arrivages repris de GESCOM ni à un PR déjà renseigné.
-- Relançable (ne fait rien la deuxième fois).

BEGIN;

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
   AND coalesce(sml.pr_kg, 0) = 0 AND coalesce(sml.prix_revient_reel, 0) = 0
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
 WHERE pol.id = x.pol_id AND coalesce(pol.pr_kg, 0) = 0;

SELECT count(*) AS lignes_calculees, min(pr_kg) AS pr_min, max(pr_kg) AS pr_max FROM lvme_pr_calc;

COMMIT;

-- Contrôle : arrivages reçus dans LVME (hors reprise GESCOM) encore sans PR. Attendu : 0
SELECT count(*) AS lignes_sans_pr
  FROM stock_stock_move_line sml JOIN stock_stock_move sm ON sm.id = sml.stock_move
 WHERE sm.type_select = 3 AND sm.status_select = 3 AND coalesce(sm.is_reversion, false) = false
   AND sm.import_id IS NULL AND sml.purchase_order_line IS NOT NULL
   AND coalesce(sml.prix_revient_reel, 0) = 0;
