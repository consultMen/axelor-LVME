-- PROD_138 : « Sélect Arrivage » de la ligne de commande client (remarque 22)
--  1. colonne « Nature » (Réel / Flottant…) dans la liste des arrivages ;
--  2. ne propose que les lots vendables : lots avec des colis en stock, ou lots non réels (flottant,
--     à embarquer). Les vieux lots vides repris de GESCOM n'y apparaissent plus (toujours visibles
--     par « Historique Lot »). Écran seulement : aucune donnée ni aucun calcul modifié. Relançable.
BEGIN;

UPDATE meta_view
   SET xml = replace(xml, '<field name="lotNumber" title="N° Lot" width="110"/>',
                          '<field name="lotNumber" title="N° Lot" width="110"/>
  <field name="natureLabel" title="Nature" width="75">
    <hilite color="info" if="natureLabel != ''Réel''"/>
  </field>'),
       version = version + 1
 WHERE module IS NULL AND name = 'lvme-selection-arrivage-grid'
   AND xml NOT LIKE '%name="natureLabel"%';

UPDATE meta_view
   SET xml = replace(xml, 'domain="self.product = :product AND self.lotArchive IS NOT TRUE"',
                          'domain="self.product = :product AND self.lotArchive IS NOT TRUE AND (self.nbColisStock &gt; 0 OR self.natureLabel != ''Réel'')"'),
       version = version + 1
 WHERE module IS NULL AND name = 'sale-order-line-form'
   AND xml LIKE '%domain="self.product = :product AND self.lotArchive IS NOT TRUE"%';

COMMIT;

-- contrôle attendu : t | t
SELECT (SELECT bool_or(xml LIKE '%name="natureLabel"%') FROM meta_view WHERE module IS NULL AND name = 'lvme-selection-arrivage-grid') AS colonne_nature,
       (SELECT bool_or(xml LIKE '%self.nbColisStock &gt; 0 OR self.natureLabel%') FROM meta_view WHERE module IS NULL AND name = 'sale-order-line-form') AS lots_vendables;
