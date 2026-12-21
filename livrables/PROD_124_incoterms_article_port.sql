-- PROD_124 : cahier de recette, remarque n° 3 (« La liste des incoterms n'apparaît pas et je n'ai pas trouvé le moyen
-- d'appliquer des frais de transport en tant que ligne article ou frais de transport à part »).
--
-- 1) Incoterms : la liste ne contenait qu'une ligne de test « incoterm - Incoterm ». On charge les 11 Incoterms 2020
--    (libellés français) et on archive la ligne de test (non supprimée). GESCOM n'a pas d'incoterm : rien à reprendre.
--    L'incoterm est une information imprimée sur les documents : il ne calcule aucun montant.
--    Répartition des frais par étape : 1 = acheteur, 2 = vendeur (sélection Axelor stock.incoterm.allocation.select).
-- 2) Article « PORT - FRAIS DE TRANSPORT » : prestation (pas de stock, pas de lot), vendable, unité UNITE, prix saisi
--    par le commercial sur la ligne. Ligne facturée comme les autres. TVA 5,5 % (taux des produits de la mer :
--    le transport facturé avec la marchandise suit le taux de la marchandise), compte 708500 « Ports et frais
--    accessoires facturés » ; à l'achat 624100 « Transports sur achats », TVA 5,5 %.
--    Le calcul existant « Port HT / Port TVA » de la fiche commande (poids × coût port/kg si port non payé) n'est
--    pas modifié.
-- Relançable. Ne demande pas de redémarrage.

BEGIN;

-- ---------- 1) Incoterms 2020 ----------
CREATE TEMP TABLE lvme_inco (code varchar, nom varchar, a int, b int, c int, d int, e int, f int, g int, h int, i int,
                             j int, k int) ON COMMIT DROP;
-- colonnes a..k : déclaration export, transport jusqu'au port d'export, déchargement camion au port d'export,
-- chargement au port d'export, transport principal jusqu'au port d'import, assurance, déchargement au port d'import,
-- chargement camion au port d'import, transport jusqu'à destination, dédouanement import, droits et taxes import
INSERT INTO lvme_inco VALUES
  ('EXW', 'À l''usine',                                    1,1,1,1,1,1,1,1,1,1,1),
  ('FCA', 'Franco transporteur',                           2,2,1,1,1,1,1,1,1,1,1),
  ('FAS', 'Franco le long du navire',                      2,2,2,1,1,1,1,1,1,1,1),
  ('FOB', 'Franco à bord',                                 2,2,2,2,1,1,1,1,1,1,1),
  ('CFR', 'Coût et fret',                                  2,2,2,2,2,1,1,1,1,1,1),
  ('CIF', 'Coût, assurance et fret',                       2,2,2,2,2,2,1,1,1,1,1),
  ('CPT', 'Port payé jusqu''à',                            2,2,2,2,2,1,2,2,2,1,1),
  ('CIP', 'Port payé, assurance comprise, jusqu''à',       2,2,2,2,2,2,2,2,2,1,1),
  ('DAP', 'Rendu au lieu de destination',                  2,2,2,2,2,2,2,2,2,1,1),
  ('DPU', 'Rendu au lieu de destination déchargé',         2,2,2,2,2,2,2,2,2,1,1),
  ('DDP', 'Rendu droits acquittés',                        2,2,2,2,2,2,2,2,2,2,2);

UPDATE stock_incoterm s SET name = i.nom, fullname = i.code || ' - ' || i.nom, archived = false,
       export_customs_declaration = i.a, carriage_to_port_of_export = i.b, unloading_of_truck_in_port_of_export = i.c,
       loading_in_port_of_export = i.d, carriage_to_port_of_import = i.e, insurance = i.f,
       unloading_in_port_of_import = i.g, loading_on_truck_in_port_of_import = i.h,
       carriage_to_place_of_destination = i.i, import_customs_clearance = i.j, import_duties_and_taxes = i.k,
       version = COALESCE(s.version, 0) + 1, updated_on = now()
  FROM lvme_inco i WHERE s.code = i.code;

INSERT INTO stock_incoterm (id, version, created_on, code, name, fullname, export_customs_declaration,
       carriage_to_port_of_export, unloading_of_truck_in_port_of_export, loading_in_port_of_export,
       carriage_to_port_of_import, insurance, unloading_in_port_of_import, loading_on_truck_in_port_of_import,
       carriage_to_place_of_destination, import_customs_clearance, import_duties_and_taxes)
SELECT nextval('stock_incoterm_seq'), 0, now(), i.code, i.nom, i.code || ' - ' || i.nom, i.a, i.b, i.c, i.d, i.e, i.f,
       i.g, i.h, i.i, i.j, i.k
  FROM lvme_inco i WHERE NOT EXISTS (SELECT 1 FROM stock_incoterm s WHERE s.code = i.code);

-- ligne de test « incoterm - Incoterm » : archivée (plus proposée), pas supprimée
UPDATE stock_incoterm SET archived = true, version = COALESCE(version, 0) + 1, updated_on = now()
 WHERE code = 'incoterm' AND COALESCE(archived, false) = false;

-- ---------- 2) Article PORT ----------
DO $$
DECLARE modele bigint; unite bigint; art bigint; gestion bigint;
        tva_v bigint; tva_a bigint; cpt_v bigint; cpt_a bigint; societe bigint;
BEGIN
  SELECT id INTO unite FROM base_unit WHERE name = 'UNT';
  SELECT id INTO tva_v FROM account_tax WHERE code = 'R2_C';
  SELECT id INTO tva_a FROM account_tax WHERE code = 'R2_D';
  SELECT id INTO cpt_v FROM account_account WHERE code = '708500';
  SELECT id INTO cpt_a FROM account_account WHERE code = '624100';
  SELECT id INTO societe FROM base_company ORDER BY id LIMIT 1;
  IF unite IS NULL OR tva_v IS NULL OR tva_a IS NULL OR cpt_v IS NULL OR cpt_a IS NULL OR societe IS NULL THEN
    RAISE EXCEPTION 'Paramétrage manquant (unité UNT, TVA R2_C / R2_D, comptes 708500 / 624100 ou société) : arrêt';
  END IF;

  SELECT id INTO art FROM base_product WHERE code = 'PORT';
  IF art IS NULL THEN
    -- copie d'une fiche article vendable existante (mêmes réglages par défaut), puis valeurs de la prestation
    SELECT id INTO modele FROM base_product
     WHERE sellable AND COALESCE(is_model, false) = false AND dtype = 'Product' AND import_origin = 'GESCOM'
     ORDER BY id LIMIT 1;
    IF modele IS NULL THEN RAISE EXCEPTION 'Aucune fiche article modèle : arrêt'; END IF;
    art := nextval('base_product_seq');
    INSERT INTO base_product
    SELECT (jsonb_populate_record(NULL::base_product, to_jsonb(p) || jsonb_build_object(
             'id', art, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL, 'updated_by', NULL,
             'code', 'PORT', 'name', 'FRAIS DE TRANSPORT', 'full_name', '[PORT] FRAIS DE TRANSPORT',
             'import_id', 'LVME-PORT', 'import_origin', NULL, 'archived', false,
             'product_type_select', 'service', 'stock_managed', false, 'sellable', true, 'purchasable', false,
             'is_shipping_costs_product', true, 'tracking_number_configuration', NULL,
             'unit', unite, 'sales_unit', unite, 'purchases_unit', unite,
             'product_family', NULL, 'product_category', NULL, 'default_supplier_partner', NULL,
             'cost_price', 0, 'avg_price', 0, 'purchase_price', 0, 'sale_price', 0, 'sale_price_ttc', 0,
             'nom_scientifique', NULL, 'poids_colis', NULL, 'description', 'Frais de transport facturés au client',
             'start_date', current_date, 'end_date', NULL))).*
      FROM base_product p WHERE p.id = modele;
    RAISE NOTICE 'Article PORT créé (id %)', art;
  ELSE
    UPDATE base_product SET name = 'FRAIS DE TRANSPORT', full_name = '[PORT] FRAIS DE TRANSPORT',
           product_type_select = 'service', stock_managed = false, sellable = true, archived = false,
           is_shipping_costs_product = true, version = COALESCE(version, 0) + 1, updated_on = now()
     WHERE id = art;
    RAISE NOTICE 'Article PORT déjà présent (id %) : remis à jour', art;
  END IF;

  -- comptes et TVA propres à l'article (prioritaires sur ceux de la famille)
  SELECT id INTO gestion FROM account_account_management WHERE product = art AND company = societe;
  IF gestion IS NULL THEN
    gestion := nextval('account_account_management_seq');
    INSERT INTO account_account_management (id, version, created_on, name, type_select, company, product,
           sale_account, purchase_account, charge_on_original_account)
    VALUES (gestion, 0, now(), 'LVME', 1, societe, art, cpt_v, cpt_a, false);
  ELSE
    UPDATE account_account_management SET sale_account = cpt_v, purchase_account = cpt_a,
           version = COALESCE(version, 0) + 1, updated_on = now() WHERE id = gestion;
  END IF;
  DELETE FROM account_account_management_sale_tax_set WHERE account_account_management = gestion;
  DELETE FROM account_account_management_purchase_tax_set WHERE account_account_management = gestion;
  INSERT INTO account_account_management_sale_tax_set VALUES (gestion, tva_v);
  INSERT INTO account_account_management_purchase_tax_set VALUES (gestion, tva_a);
END $$;

COMMIT;

-- Contrôles : 11 incoterms actifs (la ligne de test archivée) ; l'article PORT avec TVA 5,5 % et compte 708500
SELECT code, fullname FROM stock_incoterm WHERE COALESCE(archived, false) = false ORDER BY code;
SELECT p.code, p.name, p.product_type_select, p.stock_managed, p.sellable, u.name AS unite, a.code AS compte_vente,
       (SELECT string_agg(t.code, ',') FROM account_account_management_sale_tax_set s JOIN account_tax t ON t.id = s.sale_tax_set
         WHERE s.account_account_management = am.id) AS tva_vente
  FROM base_product p JOIN base_unit u ON u.id = p.unit
  JOIN account_account_management am ON am.product = p.id JOIN account_account a ON a.id = am.sale_account
 WHERE p.code = 'PORT';
