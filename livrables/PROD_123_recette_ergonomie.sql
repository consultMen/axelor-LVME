-- PROD_123 : corrections rapides d'ergonomie du cahier de recette (onglet « IA Remarques Tests »)
--   n° 2  : filtres de recherche encore en anglais (My Proposals, My Team Proposals, My Team Sales…),
--           puis tous les menus restés en anglais (App, Call for tenders, Containers…)
--   n° 18 : « Générer cmde fournisseur » depuis une commande client : la fenêtre de choix du fournisseur
--           s'intitulait « Clients » (liste des clients) ; elle ouvre maintenant la liste « Fournisseurs » de LVME.
--           Les fournisseurs proposés restent les mêmes (tiers fournisseurs de la société).
-- Les remarques n° 1 (texte des boutons coupé) et n° 2b (texte blanc sur jaune) sont corrigées dans css/lvme.css
-- (livrées avec le war).
-- Relançable. À lancer avant le démarrage de Tomcat.

BEGIN;

-- ---------- n° 2 : traductions des filtres ----------
CREATE TEMP TABLE lvme_trad (cle varchar(1024), valeur varchar(1024)) ON COMMIT DROP;
INSERT INTO lvme_trad VALUES
  ('My Proposals',              'Mes devis'),
  ('My Team Proposals',         'Devis de mon équipe'),
  ('My Team Sales',             'Ventes de mon équipe'),
  ('All clients',               'Tous les clients'),
  ('All prospects and clients', 'Tous les prospects et clients'),
  ('All suppliers',             'Tous les fournisseurs'),
  ('Invoicing Blocking',        'Facturation bloquée'),
  ('Outsourcing purchases',     'Achats de sous-traitance'),
  ('Standard purchases',        'Achats standards'),
  -- menus encore en anglais (les noms de produits Wiki, Office 365, BI, LinkScript, BPM Studio… restent tels quels)
  ('App',                       'Applications'),
  ('All connector mappers',     'Tous les mappeurs de connecteurs'),
  ('BPM Migration',             'Migration BPM'),
  ('Call for tenders',          'Appels d''offres'),
  ('Config',                    'Configuration'),
  ('Containers',                'Conteneurs'),
  ('CRON builder',              'Générateur de CRON'),
  ('DMNs',                      'Tables de décision (DMN)'),
  ('HoldBacks',                 'Retenues de garantie'),
  ('iCalendars',                'Calendriers iCal'),
  ('iEvents',                   'Événements iCal'),
  ('Manager dashboard',         'Tableau de bord du responsable'),
  ('Meta Permissions',          'Permissions des métadonnées'),
  ('Routings',                  'Gammes'),
  ('Template Rules',            'Règles de modèles'),
  -- libellé de bouton resté en anglais sur les livraisons
  ('Add stock move(s) to logistical form', 'Ajouter les livraisons au bordereau logistique');

UPDATE meta_translation m SET message_value = t.valeur, version = COALESCE(m.version, 0) + 1
  FROM lvme_trad t
 WHERE m.message_key = t.cle AND m.language = 'fr' AND m.message_value IS DISTINCT FROM t.valeur;

INSERT INTO meta_translation (id, version, message_key, message_value, language)
SELECT nextval('meta_translation_seq'), 0, t.cle, t.valeur, 'fr'
  FROM lvme_trad t
 WHERE NOT EXISTS (SELECT 1 FROM meta_translation m WHERE m.message_key = t.cle AND m.language = 'fr');

-- ---------- n° 18 : choix du fournisseur avec la liste « Fournisseurs » ----------
-- Copie dans l'admin de la fenêtre active (version calculée des modules), avec grid-view sur le champ fournisseur.
DO $$
DECLARE src text; res text; n int;
BEGIN
  SELECT xml INTO src FROM meta_view
   WHERE name = 'sale-order-generate-po-select-supplierpartner-form' AND module IS NOT NULL
     AND COALESCE(extension, false) = false
   ORDER BY priority DESC, COALESCE(computed, false) DESC LIMIT 1;
  IF src IS NULL THEN RAISE EXCEPTION 'sale-order-generate-po-select-supplierpartner-form introuvable'; END IF;
  SELECT count(*) INTO n FROM regexp_matches(src, '<field name="supplierPartnerSelect" ', 'g');
  IF n <> 1 THEN RAISE EXCEPTION 'Champ supplierPartnerSelect trouvé % fois (1 attendu) : arrêt', n; END IF;
  IF NOT EXISTS (SELECT 1 FROM meta_view WHERE name = 'lvme-fournisseur-selection-grid') THEN
    RAISE EXCEPTION 'Liste lvme-fournisseur-selection-grid absente : arrêt';
  END IF;
  res := replace(src, '<field name="supplierPartnerSelect" ',
                 '<field name="supplierPartnerSelect" grid-view="lvme-fournisseur-selection-grid" ');

  DELETE FROM meta_view WHERE name = 'sale-order-generate-po-select-supplierpartner-form' AND module IS NULL;
  INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, xml, extension, computed)
  SELECT nextval('meta_view_seq'), 0, now(), name, title, type, model, 30, res, false, false
    FROM meta_view
   WHERE name = 'sale-order-generate-po-select-supplierpartner-form' AND module IS NOT NULL
     AND COALESCE(extension, false) = false
   ORDER BY priority DESC, COALESCE(computed, false) DESC LIMIT 1;
  RAISE NOTICE 'Choix du fournisseur : liste Fournisseurs';
END $$;

COMMIT;

-- Contrôles : 0 menu visible resté en anglais (hors noms de produits) ; la fenêtre de choix du fournisseur
SELECT count(*) AS menus_sans_traduction FROM (SELECT DISTINCT title FROM meta_menu
 WHERE COALESCE(hidden, false) = false AND title IN ('App', 'All connector mappers', 'BPM Migration', 'Call for tenders',
       'Config', 'Containers', 'CRON builder', 'DMNs', 'HoldBacks', 'iCalendars', 'iEvents', 'Manager dashboard',
       'Meta Permissions', 'Routings', 'Template Rules')) m
 WHERE NOT EXISTS (SELECT 1 FROM meta_translation t WHERE t.message_key = m.title AND t.language = 'fr');
SELECT name, priority, position('lvme-fournisseur-selection-grid' IN xml) > 0 AS liste_fournisseurs
  FROM meta_view WHERE module IS NULL AND name = 'sale-order-generate-po-select-supplierpartner-form';
