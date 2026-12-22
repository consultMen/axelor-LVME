-- PROD_128 : l'incoterm ne concerne que les achats (réunion de recette du 22/12/2026).
-- Sur la fiche commande / devis client (vue admin sale-order-form), le champ Incoterm est masqué.
-- Il reste affiché et utilisable sur les commandes d'achat (réglage « Activer l'incoterm » inchangé).
-- Complété côté Java par SaleOrderServiceSupplychainImpl.isIncotermRequired() qui renvoie toujours faux :
-- plus de fenêtre « Incoterm requis » à la confirmation d'une commande client (livré avec le war).
-- Relançable. Pas de redémarrage nécessaire pour la vue (F5).

BEGIN;

UPDATE meta_view
   SET xml = replace(xml,
         '<field if="__config__.app.getApp(''stock'')?.isIncotermEnabled" name="incoterm" canEdit="false"',
         '<field if="__config__.app.getApp(''stock'')?.isIncotermEnabled" name="incoterm" hidden="true" canEdit="false"'),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL
   AND xml LIKE '%name="incoterm" canEdit="false"%';

-- Contrôle : 1 champ incoterm masqué sur la commande client
SELECT name, (xml LIKE '%name="incoterm" hidden="true"%') AS incoterm_masque
  FROM meta_view WHERE name = 'sale-order-form' AND module IS NULL;

COMMIT;
