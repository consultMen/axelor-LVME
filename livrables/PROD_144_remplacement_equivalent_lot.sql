-- PROD_144 : « Remplacer par équivalent » (remarque 4) : le lot choisi n'était pas repris sur la ligne
--   (n° lot, arrivage, frigo, origine, D.D.M., prix de revient vides ; seul l'article et la trace changeaient).
--   Cause : le groupe passait le lot par le champ d'écran $selArrivage, qui ne se transmet pas d'une action à
--   l'autre dans un même groupe. Correction : deux copies des actions « Sélect Arrivage » qui lisent directement
--   le lot équivalent choisi ($selEquivalent), puis les mêmes actions de calcul qu'avec « Sélect Arrivage ».
--   Aucune règle de calcul modifiée. Relançable. Sans redémarrage (F5), sinon redémarrer Tomcat.

BEGIN;

DELETE FROM meta_action WHERE name IN ('action-lvme-ligne-cde-equiv-ajout', 'action-lvme-ligne-cde-equiv-valeurs');

INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, archived, priority)
SELECT nextval('meta_action_seq'), 0, now(), replace(name, 'sel-arrivage-', 'equiv-'), type, model,
       replace(replace(xml, 'sel-arrivage-', 'equiv-'), 'selArrivage', 'selEquivalent'), false, false, 0
  FROM meta_action
 WHERE name IN ('action-lvme-ligne-cde-sel-arrivage-ajout', 'action-lvme-ligne-cde-sel-arrivage-valeurs');

UPDATE meta_action SET version = version + 1, xml = $x$<action-group name="action-lvme-ligne-cde-equiv-group">
  <!-- 1. trace + prix négocié mémorisé + nouvel article ; 2. actions existantes du changement d'article ;
       3. lot équivalent choisi pris comme avec « Sélect Arrivage » (PROD_144) ; 4. prix négocié remis -->
  <action name="action-lvme-ligne-cde-equiv-article"/>
  <action name="action-lvme-ligne-cde-reinit-article"/>
  <action name="action-method-sale-order-line-persist-lot-selection"/>
  <action name="action-sale-order-line-method-get-product-information"/>
  <action name="action-method-sale-order-line-copy-taux-from-sale-order"/>
  <action name="action-lvme-ligne-cde-taux-tva"/>
  <action name="action-lvme-ligne-cde-equiv-ajout"/>
  <action name="action-lvme-ligne-cde-equiv-valeurs"/>
  <action name="action-sale-order-line-method-compute-packaging"/>
  <action name="action-method-sale-order-line-persist-lot-selection"/>
  <action name="action-method-sale-order-line-set-frais-congelation-from-lot"/>
  <action name="action-method-sale-order-line-set-pr-from-lot"/>
  <action name="action-lvme-ligne-cde-equiv-prix"/>
  <action name="action-sale-order-line-method-onchange-price"/>
  <action name="action-method-sale-order-line-compute-pr-net"/>
  <action name="action-method-sale-order-line-recompute-marge-with-pr-net"/>
  <action name="action-method-sale-order-line-persist-calculs-lvme"/>
  <action name="action-lvme-ligne-cde-valeurs-lot"/>
  <action name="action-lvme-ligne-cde-equiv-vider"/>
</action-group>$x$
 WHERE name = 'action-lvme-ligne-cde-equiv-group';

COMMIT;

-- Contrôle attendu : 2 | t
SELECT (SELECT count(*) FROM meta_action WHERE name IN ('action-lvme-ligne-cde-equiv-ajout', 'action-lvme-ligne-cde-equiv-valeurs')
          AND xml LIKE '%selEquivalent%' AND xml NOT LIKE '%selArrivage%') AS actions_equiv,
       (SELECT xml LIKE '%equiv-ajout%' FROM meta_action WHERE name = 'action-lvme-ligne-cde-equiv-group') AS groupe_ok;
