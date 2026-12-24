-- PROD_146 : TVA selon le pays du tiers (réunion du 23/12/2026, « TVA à double clé »)
-- La TVA vient du produit ; la position fiscale du tiers la corrige selon le pays de son adresse :
--   France / Monaco : aucune position (TVA du produit) ; Corse (code postal 20…) : CORSE
--   pays de l'UE : CEE (intracommunautaire, autoliquidation à l'achat)
--   hors UE (DOM compris) : IMPORT pour un fournisseur, IE pour un client
-- Fiche tiers :
--   - ajout / modification d'une adresse postale : position fiscale recalculée (modifiable à la main ensuite)
--   - enregistrement d'un client ou d'un fournisseur : pays obligatoire ; position remplie si elle est vide
-- Rattrapage : tiers qui ont un pays mais pas de position fiscale. Les positions déjà renseignées (reprises du
-- GESCOM) ne sont pas modifiées ; les incohérences sont listées à la fin pour décision.
-- Java livré avec le war (LvmePositionFiscaleController) : lancer APRÈS le déploiement. Relançable.

BEGIN;

DELETE FROM meta_action WHERE name IN ('action-lvme-tiers-position-fiscale', 'action-lvme-tiers-controle-pays');
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, archived, priority)
VALUES
 (nextval('meta_action_seq'), 0, now(), 'action-lvme-tiers-position-fiscale', 'action-method', 'com.axelor.apps.base.db.Partner',
'<action-method name="action-lvme-tiers-position-fiscale">
  <!-- LVME (PROD_146) : position fiscale déduite du pays de l''adresse -->
  <call class="com.axelor.apps.supplychain.web.LvmePositionFiscaleController" method="changementAdresse"/>
</action-method>', false, false, 0),
 (nextval('meta_action_seq'), 0, now(), 'action-lvme-tiers-controle-pays', 'action-method', 'com.axelor.apps.base.db.Partner',
'<action-method name="action-lvme-tiers-controle-pays">
  <!-- LVME (PROD_146) : pays obligatoire pour un client / fournisseur, position fiscale remplie si vide -->
  <call class="com.axelor.apps.supplychain.web.LvmePositionFiscaleController" method="controleEnregistrement"/>
</action-method>', false, false, 0);

UPDATE meta_view
   SET xml = replace(xml,
         '<field name="partnerAddressList" colSpan="12" form-view="partner-address-form" grid-view="partner-address-grid">',
         '<field name="partnerAddressList" colSpan="12" form-view="partner-address-form" grid-view="partner-address-grid" onChange="action-lvme-tiers-position-fiscale">'),
       version = version + 1
 WHERE name = 'partner-form' AND module IS NULL
   AND xml NOT LIKE '%action-lvme-tiers-position-fiscale%';

UPDATE meta_view
   SET xml = replace(xml, 'onSave="action-lvme-compta-fiche-client-creation,', 'onSave="action-lvme-tiers-controle-pays,action-lvme-compta-fiche-client-creation,'),
       version = version + 1
 WHERE name = 'partner-form' AND module IS NULL
   AND xml NOT LIKE '%action-lvme-tiers-controle-pays%';

-- ---------- rattrapage des tiers avec pays et sans position ----------
CREATE TEMP TABLE lvme_pays_ue (cle text) ON COMMIT DROP;
INSERT INTO lvme_pays_ue VALUES
 ('AT'),('BE'),('BG'),('CY'),('CZ'),('DE'),('DK'),('EE'),('ES'),('FI'),('GR'),('HR'),('HU'),('IE'),('IT'),
 ('LT'),('LU'),('LV'),('MT'),('NL'),('PL'),('PT'),('RO'),('SE'),('SI'),('SK'),
 ('AUTRICHE'),('BELGIQUE'),('BULGARIE'),('CHYPRE'),('TCHEQUIE'),('REPUBLIQUE TCHEQUE'),('ALLEMAGNE'),('DANEMARK'),
 ('ESTONIE'),('ESPAGNE'),('FINLANDE'),('GRECE'),('CROATIE'),('HONGRIE'),('IRLANDE'),('ITALIE'),('LITUANIE'),
 ('LUXEMBOURG'),('LETTONIE'),('MALTE'),('PAYS-BAS'),('PAYS BAS'),('POLOGNE'),('PORTUGAL'),('ROUMANIE'),('SUEDE'),
 ('SLOVENIE'),('SLOVAQUIE');

CREATE TEMP TABLE lvme_tiers_pays ON COMMIT DROP AS
SELECT p.id, p.is_customer, p.is_supplier, p.fiscal_position,
       CASE
         WHEN upper(coalesce(c.alpha2code, '')) IN ('FR', 'MC') OR upper(c.name) IN ('FRANCE', 'MONACO') THEN
           CASE WHEN btrim(coalesce(NULLIF(a.zip, ''), a.addressl6, '')) LIKE '20%' THEN 'CORSE' ELSE NULL END
         WHEN upper(coalesce(c.alpha2code, '')) IN (SELECT cle FROM lvme_pays_ue)
           OR upper(c.name) IN (SELECT cle FROM lvme_pays_ue) THEN 'CEE'
         WHEN p.is_supplier AND NOT coalesce(p.is_customer, false) THEN 'IMPORT'
         ELSE 'IE'
       END AS code_attendu
  FROM base_partner p
  JOIN base_address a ON a.id = p.main_address
  JOIN base_country c ON c.id = a.country
 WHERE (p.is_customer OR p.is_supplier) AND NOT coalesce(p.is_contact, false);

UPDATE base_partner p
   SET fiscal_position = fp.id, version = p.version + 1
  FROM lvme_tiers_pays t
  JOIN account_fiscal_position fp ON fp.code = t.code_attendu
 WHERE p.id = t.id AND p.fiscal_position IS NULL;

-- ---------- contrôles ----------
SELECT
  (SELECT count(*) FROM meta_view WHERE name = 'partner-form' AND module IS NULL
      AND xml LIKE '%action-lvme-tiers-position-fiscale%' AND xml LIKE '%action-lvme-tiers-controle-pays%') AS fiche_tiers,
  (SELECT count(*) FROM base_partner p WHERE (p.is_customer OR p.is_supplier) AND NOT coalesce(p.is_contact, false)
      AND NOT coalesce(p.archived, false) AND NOT EXISTS (SELECT 1 FROM base_address a WHERE a.id = p.main_address AND a.country IS NOT NULL)) AS tiers_sans_pays;

-- Incohérences reprises du GESCOM (non modifiées) : position renseignée différente de celle du pays
SELECT CASE WHEN p.is_supplier AND NOT coalesce(p.is_customer, false) THEN 'fournisseur' ELSE 'client' END AS genre,
       c.name AS pays, fp.code AS position_actuelle, coalesce(t.code_attendu, '(aucune)') AS position_du_pays, count(*) AS nb
  FROM lvme_tiers_pays t
  JOIN base_partner p ON p.id = t.id
  JOIN base_address a ON a.id = p.main_address
  JOIN base_country c ON c.id = a.country
  JOIN account_fiscal_position fp ON fp.id = t.fiscal_position
 WHERE fp.code IS DISTINCT FROM t.code_attendu AND fp.code <> 'STD'
 GROUP BY 1, 2, 3, 4
 ORDER BY 5 DESC;

COMMIT;
