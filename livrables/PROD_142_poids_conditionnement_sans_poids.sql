-- PROD_142 : poids des lignes de vente dont le conditionnement n'a pas de poids par colis (23/12/2026)
--   Cas « POIDS PESE » (colis pesés un par un) : le poids de la ligne était 0 (nb colis × 0 kg).
--   Règle : conditionnement SANS poids par colis ET article vendu au KG → poids = quantité saisie (kg).
--   Conditionnement avec un poids par colis : calcul inchangé (colis × poids colis × coef. net).
--   Autres unités (pièce, colis…) : rien ne change.
--   À passer avec le war qui contient SaleOrderLineController.poidsDepuisQuantite. Relançable.

BEGIN;

-- 1. Action : quantité modifiée → poids recalculé (seulement dans le cas ci-dessus)
DELETE FROM meta_action WHERE module IS NULL AND name = 'action-lvme-ligne-cde-poids-qte';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-poids-qte', 'action-method', NULL,
$X$<action-method name="action-lvme-ligne-cde-poids-qte">
  <call class="com.axelor.apps.supplychain.web.SaleOrderLineController" method="poidsDepuisQuantite"/>
</action-method>$X$, false, false, 0);

-- 2. Fiche ligne de commande : appelée au changement de « Qtes Commandées »
UPDATE meta_view
   SET xml = replace(xml,
         'onChange="action-group-sale-saleorderline-qty-onchange,',
         'onChange="action-group-sale-saleorderline-qty-onchange,action-lvme-ligne-cde-poids-qte,'),
       version = version + 1
 WHERE name = 'sale-order-line-form' AND module IS NULL
   AND xml NOT LIKE '%action-lvme-ligne-cde-poids-qte%';

-- 3. Lignes déjà saisies dans ce cas (poids à 0) : poids = quantité
UPDATE sale_sale_order_line l
   SET poids_total_net = round(l.qty, 3)
  FROM purchase_conditionnement c, base_unit u
 WHERE c.id = l.conditionnement AND u.id = l.unit
   AND coalesce(c.poids_par_colis, 0) = 0
   AND upper(trim(u.name)) = 'KG'
   AND coalesce(l.poids_total_net, 0) = 0
   AND coalesce(l.qty, 0) > 0;

COMMIT;

-- Contrôle attendu : 1 | t | 0
SELECT (SELECT count(*) FROM meta_action WHERE module IS NULL AND name = 'action-lvme-ligne-cde-poids-qte') AS action,
       (SELECT xml LIKE '%action-lvme-ligne-cde-poids-qte%' FROM meta_view WHERE module IS NULL AND name = 'sale-order-line-form') AS fiche_ligne,
       (SELECT count(*) FROM sale_sale_order_line l
          JOIN purchase_conditionnement c ON c.id = l.conditionnement
          JOIN base_unit u ON u.id = l.unit
         WHERE coalesce(c.poids_par_colis, 0) = 0 AND upper(trim(u.name)) = 'KG'
           AND coalesce(l.poids_total_net, 0) = 0 AND coalesce(l.qty, 0) > 0) AS lignes_kg_sans_poids;
