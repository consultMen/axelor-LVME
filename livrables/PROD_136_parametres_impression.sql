-- PROD_136 : paramètres d'impression manquants (recette, test facture CEE du 23/12/2026)
-- Axelor refuse d'imprimer une facture (et la remet sans paramètres aux pièces suivantes) quand elle n'a pas de
-- « paramètres d'impression » : « Merci de remplir les paramètres d'impression sur la facture ».
-- Les commandes, BL et factures repris de GESCOM (SQL) n'en ont pas, et les pièces créées par l'utilisateur
-- admin non plus (pas de société active : la valeur par défaut vient de la société active de l'utilisateur ;
-- une facture générée depuis une commande reprend ceux de la commande).
-- Ce script :
--   1) donne la société LVME comme société active aux utilisateurs qui n'en ont pas (sauf biUser) ;
--   2) met les paramètres d'impression de la société sur les commandes clients / fournisseurs, BL et factures
--      qui n'en ont pas.
-- Données seulement, aucun calcul modifié. Relançable.
BEGIN;

UPDATE auth_user u
   SET active_company = (SELECT id FROM base_company ORDER BY id LIMIT 1),
       version = u.version + 1
 WHERE u.active_company IS NULL
   AND u.code <> 'biUser'
   AND (SELECT count(*) FROM base_company) = 1;

UPDATE sale_sale_order o SET printing_settings = c.printing_settings
  FROM base_company c
 WHERE c.id = o.company AND o.printing_settings IS NULL AND c.printing_settings IS NOT NULL;

UPDATE purchase_purchase_order o SET printing_settings = c.printing_settings
  FROM base_company c
 WHERE c.id = o.company AND o.printing_settings IS NULL AND c.printing_settings IS NOT NULL;

UPDATE stock_stock_move m SET printing_settings = c.printing_settings
  FROM base_company c
 WHERE c.id = m.company AND m.printing_settings IS NULL AND c.printing_settings IS NOT NULL;

UPDATE account_invoice i SET printing_settings = c.printing_settings
  FROM base_company c
 WHERE c.id = i.company AND i.printing_settings IS NULL AND c.printing_settings IS NOT NULL;

COMMIT;

-- Contrôle attendu : toutes les colonnes « sans » à 0
SELECT (SELECT count(*) FROM auth_user WHERE active_company IS NULL AND code <> 'biUser') AS users_sans_societe,
       (SELECT count(*) FROM sale_sale_order WHERE printing_settings IS NULL) AS commandes_sans,
       (SELECT count(*) FROM purchase_purchase_order WHERE printing_settings IS NULL) AS achats_sans,
       (SELECT count(*) FROM stock_stock_move WHERE printing_settings IS NULL) AS bl_sans,
       (SELECT count(*) FROM account_invoice WHERE printing_settings IS NULL) AS factures_sans;
