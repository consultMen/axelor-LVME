-- PROD_125 : cahier de recette, remarques n° 23 (« Blocage de génération de facture : la TVA applicable à
-- l'organisation ne semble pas être configurée ») et n° 21 / REC-024 (« TVA 20 % appliquée sur des produits de la
-- mer… attendu 5,5 % selon le produit et le pays du client, texte fiscal adapté en pied de facture »).
-- Conception validée le 21/12/2026 : règles reprises de la table GESCOM IMPUT_TVA, port à 20 % comme GESCOM,
-- comptes de vente GESCOM, mentions d'exonération art. 262 ter I (CEE) et 262 I (Export) du CGI.
--
-- 1) Régime de TVA « sur les débits » (livraison de biens) sur les fiches comptables de tous les tiers, fiche
--    comptable de la société LVME créée, régime « biens » sur les comptes de TVA : débloque le calcul de la TVA
--    des factures.
-- 2) Articles (famille « Produit surgelé ») : TVA 5,5 % à la vente (R2_C) et à l'achat (R2_D) au lieu de 20 %,
--    compte de vente 7071000 « Ventes marchandises 5,5% » (GESCOM 7071000) au lieu de 701100 « Produits finis ».
-- 3) Article PORT : TVA 20 % (GESCOM « PORT S/MARCH. »), compte 7085000 « Ports et frais accessoires facturés »
--    (GESCOM 7085000, créé).
-- 4) Positions fiscales des tiers reprises de GESCOM (clients : champ « position » ; fournisseurs : « code TVA ») :
--      Corse  (20) → CORSE  : 5,5 % → 2,1 % (U_C), compte 7072000
--      C.E.E. (13) → CEE    : exonéré (UE_X_C), compte 7075000, mention art. 262 ter I du CGI
--      Export (5)  → IE     : exonéré (EXP_X_C), compte 7073000, mention art. 262 I du CGI
--      France (1), Monaco (2), sans code (0) : pas de position (5,5 %, compte 7071000)
--    Fournisseurs : Export (5) → IMPORT, C.E.E. (13) → CEE.
-- Les commandes et factures déjà migrées ne sont pas modifiées : le paramétrage vaut pour les nouvelles pièces.
-- Relançable. Ne demande pas de redémarrage.

BEGIN;

DO $$
DECLARE
  societe bigint; part_societe bigint; famille bigint; art_port bigint; gest_fam bigint; gest_port bigint;
  t_r2c bigint; t_r2d bigint; t_nc bigint; t_nd bigint; t_uc bigint;
  c7071 bigint; c7072 bigint; c7073 bigint; c7075 bigint; c708500 bigint; c7085 bigint;
  fp_corse bigint; fp_cee bigint; fp_ie bigint; fp_import bigint; eq bigint; nb int;
BEGIN
  SELECT id, partner INTO societe, part_societe FROM base_company ORDER BY id LIMIT 1;
  SELECT id INTO t_r2c FROM account_tax WHERE code = 'R2_C';
  SELECT id INTO t_r2d FROM account_tax WHERE code = 'R2_D';
  SELECT id INTO t_nc  FROM account_tax WHERE code = 'N_C';
  SELECT id INTO t_nd  FROM account_tax WHERE code = 'N_D';
  SELECT id INTO t_uc  FROM account_tax WHERE code = 'U_C';
  SELECT id INTO c7071 FROM account_account WHERE code = '7071000' AND company = societe;
  SELECT id INTO c7072 FROM account_account WHERE code = '7072000' AND company = societe;
  SELECT id INTO c7073 FROM account_account WHERE code = '7073000' AND company = societe;
  SELECT id INTO c7075 FROM account_account WHERE code = '7075000' AND company = societe;
  SELECT id INTO c708500 FROM account_account WHERE code = '708500' AND company = societe;
  SELECT id INTO fp_corse  FROM account_fiscal_position WHERE code = 'CORSE';
  SELECT id INTO fp_cee    FROM account_fiscal_position WHERE code = 'CEE';
  SELECT id INTO fp_ie     FROM account_fiscal_position WHERE code = 'IE';
  SELECT id INTO fp_import FROM account_fiscal_position WHERE code = 'IMPORT';
  SELECT product_family INTO famille FROM account_account_management WHERE id = 36;
  SELECT id INTO art_port FROM base_product WHERE code = 'PORT';

  -- Comptes de vente GESCOM et position fiscale Corse : créés à la main en recette (14/08/2026), absents en
  -- prod -> créés ici s'ils manquent (copie du compte 708500 de la société, sans compte parent).
  IF societe IS NOT NULL AND c708500 IS NOT NULL THEN
    IF c7071 IS NULL THEN
      c7071 := nextval('account_account_seq');
      INSERT INTO account_account SELECT (jsonb_populate_record(NULL::account_account, to_jsonb(a) || jsonb_build_object(
        'id', c7071, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL, 'updated_by', NULL,
        'import_id', NULL, 'import_origin', NULL, 'parent_account', NULL, 'vat_system_select', 1,
        'code', '7071000', 'name', 'Ventes marchandises 5,5%'))).* FROM account_account a WHERE a.id = c708500;
      RAISE NOTICE 'Compte 7071000 créé';
    END IF;
    IF c7072 IS NULL THEN
      c7072 := nextval('account_account_seq');
      INSERT INTO account_account SELECT (jsonb_populate_record(NULL::account_account, to_jsonb(a) || jsonb_build_object(
        'id', c7072, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL, 'updated_by', NULL,
        'import_id', NULL, 'import_origin', NULL, 'parent_account', NULL, 'vat_system_select', 1,
        'code', '7072000', 'name', 'Ventes marchandises Corse'))).* FROM account_account a WHERE a.id = c708500;
      RAISE NOTICE 'Compte 7072000 créé';
    END IF;
    IF c7073 IS NULL THEN
      c7073 := nextval('account_account_seq');
      INSERT INTO account_account SELECT (jsonb_populate_record(NULL::account_account, to_jsonb(a) || jsonb_build_object(
        'id', c7073, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL, 'updated_by', NULL,
        'import_id', NULL, 'import_origin', NULL, 'parent_account', NULL, 'vat_system_select', 1,
        'code', '7073000', 'name', 'Ventes marchandises Export'))).* FROM account_account a WHERE a.id = c708500;
      RAISE NOTICE 'Compte 7073000 créé';
    END IF;
    IF c7075 IS NULL THEN
      c7075 := nextval('account_account_seq');
      INSERT INTO account_account SELECT (jsonb_populate_record(NULL::account_account, to_jsonb(a) || jsonb_build_object(
        'id', c7075, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL, 'updated_by', NULL,
        'import_id', NULL, 'import_origin', NULL, 'parent_account', NULL, 'vat_system_select', 1,
        'code', '7075000', 'name', 'Ventes exonérées CEE'))).* FROM account_account a WHERE a.id = c708500;
      RAISE NOTICE 'Compte 7075000 créé';
    END IF;
  END IF;
  IF fp_corse IS NULL THEN
    fp_corse := nextval('account_fiscal_position_seq');
    INSERT INTO account_fiscal_position (id, version, created_on, code, name, customer_specific_note)
    VALUES (fp_corse, 0, now(), 'CORSE', 'Corse', false);
    RAISE NOTICE 'Position fiscale CORSE créée';
  END IF;
  IF societe IS NULL OR part_societe IS NULL OR t_r2c IS NULL OR t_r2d IS NULL OR t_nc IS NULL OR t_nd IS NULL
     OR t_uc IS NULL OR c7071 IS NULL OR c7072 IS NULL OR c7073 IS NULL OR c7075 IS NULL OR c708500 IS NULL
     OR fp_corse IS NULL OR fp_cee IS NULL OR fp_ie IS NULL OR fp_import IS NULL OR famille IS NULL
     OR art_port IS NULL THEN
    RAISE EXCEPTION 'Paramétrage de base manquant (société, taxes, comptes 707x000, positions fiscales, famille, article PORT : lancer PROD_124 avant) : arrêt';
  END IF;

  -- ---------- 1) Régime de TVA ----------
  UPDATE account_accounting_situation SET vat_system_select = 2, version = COALESCE(version, 0) + 1, updated_on = now()
   WHERE COALESCE(vat_system_select, 0) = 0;
  GET DIAGNOSTICS nb = ROW_COUNT; RAISE NOTICE 'Fiches comptables des tiers passées en TVA sur les débits : %', nb;

  IF NOT EXISTS (SELECT 1 FROM account_accounting_situation WHERE partner = part_societe AND company = societe) THEN
    INSERT INTO account_accounting_situation (id, version, created_on, partner, company, vat_system_select)
    VALUES (nextval('account_accounting_situation_seq'), 0, now(), part_societe, societe, 2);
    RAISE NOTICE 'Fiche comptable de la société LVME créée';
  END IF;

  -- comptes de TVA utilisés par les taxes : régime « biens » (débits)
  UPDATE account_account a SET vat_system_select = 1, version = COALESCE(a.version, 0) + 1, updated_on = now()
   WHERE COALESCE(a.vat_system_select, 0) = 0
     AND a.id IN (SELECT unnest(ARRAY[sale_tax_vat_system1account, sale_tax_vat_system2account,
                                      purchase_tax_vat_system1account, purchase_tax_vat_system2account])
                    FROM account_account_management WHERE tax IS NOT NULL);
  GET DIAGNOSTICS nb = ROW_COUNT; RAISE NOTICE 'Comptes de TVA mis au régime biens : %', nb;

  -- ---------- 2) Famille « Produit surgelé » : 5,5 % et compte 7071000 ----------
  gest_fam := 36;
  UPDATE account_account_management SET sale_account = c7071, version = COALESCE(version, 0) + 1, updated_on = now()
   WHERE id = gest_fam;
  DELETE FROM account_account_management_sale_tax_set WHERE account_account_management = gest_fam;
  DELETE FROM account_account_management_purchase_tax_set WHERE account_account_management = gest_fam;
  INSERT INTO account_account_management_sale_tax_set VALUES (gest_fam, t_r2c);
  INSERT INTO account_account_management_purchase_tax_set VALUES (gest_fam, t_r2d);

  -- ---------- 3) Article PORT : 20 %, compte 7085000 ----------
  SELECT id INTO c7085 FROM account_account WHERE code = '7085000' AND company = societe;
  IF c7085 IS NULL THEN
    c7085 := nextval('account_account_seq');
    INSERT INTO account_account
    SELECT (jsonb_populate_record(NULL::account_account, to_jsonb(a) || jsonb_build_object(
             'id', c7085, 'version', 0, 'created_on', now(), 'updated_on', NULL, 'created_by', NULL,
             'updated_by', NULL, 'import_id', NULL, 'import_origin', NULL,
             'code', '7085000', 'name', 'Ports et frais accessoires facturés'))).*
      FROM account_account a WHERE a.id = c708500;
    RAISE NOTICE 'Compte 7085000 créé';
  END IF;
  SELECT id INTO gest_port FROM account_account_management WHERE product = art_port AND company = societe;
  UPDATE account_account_management SET sale_account = c7085, version = COALESCE(version, 0) + 1, updated_on = now()
   WHERE id = gest_port;
  DELETE FROM account_account_management_sale_tax_set WHERE account_account_management = gest_port;
  DELETE FROM account_account_management_purchase_tax_set WHERE account_account_management = gest_port;
  INSERT INTO account_account_management_sale_tax_set VALUES (gest_port, t_nc);
  INSERT INTO account_account_management_purchase_tax_set VALUES (gest_port, t_nd);

  -- ---------- 4) Positions fiscales ----------
  -- Corse : 5,5 % → 2,1 % (la règle n'existait pas)
  IF NOT EXISTS (SELECT 1 FROM account_tax_equiv e JOIN account_tax_equiv_from_tax_set f ON f.account_tax_equiv = e.id
                  WHERE e.fiscal_position = fp_corse AND f.from_tax_set = t_r2c) THEN
    eq := nextval('account_tax_equiv_seq');
    INSERT INTO account_tax_equiv (id, version, created_on, fiscal_position, reverse_charge)
    VALUES (eq, 0, now(), fp_corse, false);
    INSERT INTO account_tax_equiv_from_tax_set VALUES (eq, t_r2c);
    INSERT INTO account_tax_equiv_to_tax_set VALUES (eq, t_uc);
  END IF;

  -- comptes de vente par position, à partir du compte 7071000 de la famille
  INSERT INTO account_account_equiv (id, version, created_on, fiscal_position, from_account, to_account)
  SELECT nextval('account_account_equiv_seq'), 0, now(), x.fp, c7071, x.cpt
    FROM (VALUES (fp_corse, c7072), (fp_cee, c7075), (fp_ie, c7073)) AS x(fp, cpt)
   WHERE NOT EXISTS (SELECT 1 FROM account_account_equiv e WHERE e.fiscal_position = x.fp AND e.from_account = c7071);

  -- mentions d'exonération en pied de facture
  UPDATE account_fiscal_position SET customer_specific_note = true,
         customer_specific_note_text = 'Exonération de TVA, article 262 ter I du CGI',
         version = COALESCE(version, 0) + 1, updated_on = now() WHERE id = fp_cee;
  UPDATE account_fiscal_position SET customer_specific_note = true,
         customer_specific_note_text = 'Exonération de TVA, article 262 I du CGI',
         version = COALESCE(version, 0) + 1, updated_on = now() WHERE id = fp_ie;
  UPDATE account_tax_equiv SET specific_note = 'Exonération de TVA, article 262 ter I du CGI'
   WHERE fiscal_position = fp_cee AND COALESCE(reverse_charge, false) = false;
  UPDATE account_tax_equiv SET specific_note = 'Exonération de TVA, article 262 I du CGI'
   WHERE fiscal_position = fp_ie AND COALESCE(reverse_charge, false) = false;

  -- clients (champ « position » GESCOM)
  UPDATE base_partner p SET fiscal_position = CASE btrim(c.position) WHEN '20' THEN fp_corse WHEN '13' THEN fp_cee
                                                                      WHEN '5' THEN fp_ie END,
         version = COALESCE(p.version, 0) + 1, updated_on = now()
    FROM gescom.clients c
   WHERE p.import_id = 'GESCOM-CLI-' || btrim(c.clcleunik) AND btrim(c.position) IN ('20', '13', '5')
     AND p.fiscal_position IS DISTINCT FROM CASE btrim(c.position) WHEN '20' THEN fp_corse WHEN '13' THEN fp_cee
                                                                   WHEN '5' THEN fp_ie END;
  GET DIAGNOSTICS nb = ROW_COUNT; RAISE NOTICE 'Clients avec position fiscale Corse / CEE / Export : %', nb;

  -- fournisseurs (« code TVA » GESCOM)
  UPDATE base_partner p SET fiscal_position = CASE btrim(f.code_tva) WHEN '5' THEN fp_import ELSE fp_cee END,
         version = COALESCE(p.version, 0) + 1, updated_on = now()
    FROM gescom.fou f
   WHERE p.import_id = 'GESCOM-FOU-' || btrim(f.focleunik) AND btrim(f.code_tva) IN ('5', '13')
     AND p.fiscal_position IS DISTINCT FROM CASE btrim(f.code_tva) WHEN '5' THEN fp_import ELSE fp_cee END;
  GET DIAGNOSTICS nb = ROW_COUNT; RAISE NOTICE 'Fournisseurs avec position fiscale Import / CEE : %', nb;
END $$;

COMMIT;

-- Contrôles
SELECT 'fiches comptables sans régime TVA' AS controle, count(*)::text AS valeur
  FROM account_accounting_situation WHERE COALESCE(vat_system_select, 0) = 0
UNION ALL SELECT 'fiche comptable société LVME', count(*)::text
  FROM account_accounting_situation s JOIN base_company c ON c.partner = s.partner AND c.id = s.company
UNION ALL SELECT 'famille Produit surgelé : TVA vente / achat / compte',
       (SELECT string_agg(t.code, ',') FROM account_account_management_sale_tax_set x JOIN account_tax t ON t.id = x.sale_tax_set WHERE x.account_account_management = 36)
       || ' / ' || (SELECT string_agg(t.code, ',') FROM account_account_management_purchase_tax_set x JOIN account_tax t ON t.id = x.purchase_tax_set WHERE x.account_account_management = 36)
       || ' / ' || (SELECT a.code FROM account_account_management m JOIN account_account a ON a.id = m.sale_account WHERE m.id = 36)
UNION ALL SELECT 'article PORT : TVA vente / compte',
       (SELECT string_agg(t.code, ',') FROM account_account_management m JOIN account_account_management_sale_tax_set x ON x.account_account_management = m.id JOIN account_tax t ON t.id = x.sale_tax_set JOIN base_product p ON p.id = m.product WHERE p.code = 'PORT')
       || ' / ' || (SELECT a.code FROM account_account_management m JOIN account_account a ON a.id = m.sale_account JOIN base_product p ON p.id = m.product WHERE p.code = 'PORT')
UNION ALL SELECT 'clients par position fiscale', string_agg(x, ', ') FROM (
  SELECT coalesce(fp.code, 'France') || ' ' || count(*) x FROM base_partner p LEFT JOIN account_fiscal_position fp ON fp.id = p.fiscal_position
   WHERE p.import_id LIKE 'GESCOM-CLI-%' GROUP BY fp.code ORDER BY 1) y
UNION ALL SELECT 'fournisseurs par position fiscale', string_agg(x, ', ') FROM (
  SELECT coalesce(fp.code, 'France') || ' ' || count(*) x FROM base_partner p LEFT JOIN account_fiscal_position fp ON fp.id = p.fiscal_position
   WHERE p.import_id LIKE 'GESCOM-FOU-%' GROUP BY fp.code ORDER BY 1) y;
