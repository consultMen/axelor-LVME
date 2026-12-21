-- PROD_126 : lignes de commande reprises de GESCOM non reprises sur la facture.
-- Constaté le 21/12/2026 en testant la génération de facture (recette, remarque 23) : la facture d'une commande ne
-- contenait que les lignes saisies dans LVME. Axelor ne facture que les lignes en mode de facturation « Standard »
-- (invoicing_mode_select = 1) ; les lignes reprises par MIG_06 / MIG_13 / MIG_16 avaient ce champ vide.
-- Sans ce correctif, la facture des 222 commandes en cours reprises de GESCOM (MIG_16) sortirait vide.
-- Ne change aucun montant ni aucune règle de calcul. Relançable. Ne demande pas de redémarrage.

BEGIN;

UPDATE sale_sale_order_line SET invoicing_mode_select = 1
 WHERE invoicing_mode_select IS DISTINCT FROM 1;

COMMIT;

-- Contrôle : 0 ligne sans mode de facturation
SELECT count(*) AS lignes_sans_mode_standard FROM sale_sale_order_line WHERE invoicing_mode_select IS DISTINCT FROM 1;
