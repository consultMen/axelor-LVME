-- PROD_132 : compte d'achat des articles = 607000 « Achats de marchandises » (comme GESCOM 6070000)
-- Avant : la famille « Produit surgelé » (tous les articles) avait le compte d'achat par défaut Axelor
-- 602000 « Autres approvisionnements », sans régime de TVA -> la saisie d'une facture fournisseur échoue
-- (« régime TVA non renseigné pour le compte comptable 602000 »).
-- Paramétrage seulement, relançable, aucune facture existante modifiée.
BEGIN;

UPDATE account_account_management am
   SET purchase_account = (SELECT id FROM account_account WHERE code = '607000' LIMIT 1),
       version = COALESCE(am.version, 0) + 1, updated_on = now()
 WHERE am.purchase_account = (SELECT id FROM account_account WHERE code = '602000' LIMIT 1)
   AND EXISTS (SELECT 1 FROM account_account WHERE code = '607000');

COMMIT;

-- Contrôle : la famille doit afficher 607000 / régime 1
SELECT f.name AS famille, pa.code AS compte_achat, pa.vat_system_select AS regime_tva, sa.code AS compte_vente
  FROM account_account_management am
  JOIN base_product_family f ON f.id = am.product_family
  JOIN account_account pa ON pa.id = am.purchase_account
  LEFT JOIN account_account sa ON sa.id = am.sale_account
 WHERE am.type_select = 1;
