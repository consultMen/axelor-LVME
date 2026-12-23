-- PROD_141 : frais de transport des commandes clients (REC-037, 23/12/2026)
--   À lancer AVANT de démarrer le nouveau war (il ajoute des colonnes).
--   - Société : tarif transport standard 0,42 €/kg et tarif Corse 0,55 €/kg (valeurs habituelles des
--     commandes GESCOM depuis 2024), modifiables sur la fiche société.
--   - Commande : coût port/kg proposé au choix du client / de l'adresse de livraison ; s'il est modifié,
--     les lignes, P.R. net et marges sont recalculés aussitôt (sans bouton).
--   - Case « Transport inclus dans les prix » : cochée d'office pour un client supermarché, modifiable ;
--     cochée, le coût du transport est ajouté automatiquement au prix unitaire des lignes.
--   - Ligne : coût port/kg (prix négocié client-produit, sinon commande) ajouté au P.R. net.
-- Relançable.

BEGIN;

-- 1. Colonnes
ALTER TABLE base_company ADD COLUMN IF NOT EXISTS tarif_transport_kg numeric(10,4) DEFAULT 0.42;
ALTER TABLE base_company ADD COLUMN IF NOT EXISTS tarif_transport_corse_kg numeric(10,4) DEFAULT 0.55;
ALTER TABLE sale_sale_order ADD COLUMN IF NOT EXISTS transport_inclus_prix boolean;
ALTER TABLE sale_sale_order_line ADD COLUMN IF NOT EXISTS cout_port_kg numeric(10,4);
ALTER TABLE sale_sale_order_line ADD COLUMN IF NOT EXISTS surcout_transport numeric(10,4);
UPDATE base_company SET tarif_transport_kg = 0.42 WHERE tarif_transport_kg IS NULL;
UPDATE base_company SET tarif_transport_corse_kg = 0.55 WHERE tarif_transport_corse_kg IS NULL;

-- 2. Actions
DELETE FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-transport-%';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-transport-choix-client', 'action-method', NULL,
$X$<action-method name="action-lvme-transport-choix-client">
  <call class="com.axelor.apps.supplychain.web.LvmeTransportController" method="choixClient"/>
</action-method>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-transport-cout-defaut', 'action-method', NULL,
$X$<action-method name="action-lvme-transport-cout-defaut">
  <call class="com.axelor.apps.supplychain.web.LvmeTransportController" method="coutPortDefaut"/>
</action-method>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-transport-cout-modifie', 'action-method', NULL,
$X$<action-method name="action-lvme-transport-cout-modifie">
  <call class="com.axelor.apps.supplychain.web.LvmeTransportController" method="coutPortModifie"/>
</action-method>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-transport-recalcul', 'action-method', NULL,
$X$<action-method name="action-lvme-transport-recalcul">
  <call class="com.axelor.apps.supplychain.web.LvmeTransportController" method="appliquerTransport"/>
</action-method>$X$, false, false, 0);

-- 3. Fiche commande client
--    a) on retire d'abord ce qu'une version précédente de ce script aurait ajouté (relançable)
UPDATE meta_view
   SET xml = regexp_replace(regexp_replace(regexp_replace(regexp_replace(xml,
         ',action-lvme-transport-[a-z-]+', '', 'g'),
         '<field name="coutPortKg" title="Coût port/kg" colSpan="4" x-scale="2"[^>]*/>',
         '<field name="coutPortKg" title="Coût port/kg" colSpan="4" x-scale="2"/>'),
         '<button name="lvme(Ventiler|Retirer)TransportBtn"[^>]*/>', '', 'g'),
         '<field name="transportInclusPrix"[^>]*/>', '', 'g'),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL
   AND (xml LIKE '%action-lvme-transport-%' OR xml LIKE '%TransportBtn%' OR xml LIKE '%transportInclusPrix%');
--    b) choix du client : coût port/kg proposé et case cochée pour un supermarché ;
--       adresse de livraison : coût port/kg proposé (Corse) ;
--       ligne ajoutée / modifiée : transport appliqué aux prix et marges
UPDATE meta_view
   SET xml = replace(replace(replace(xml,
         'onChange="action-sale-order-method-client-partner-onchange,action-sale-order-record-set-remise-rfa"',
         'onChange="action-sale-order-method-client-partner-onchange,action-sale-order-record-set-remise-rfa,action-lvme-transport-choix-client"'),
         'onChange="action-sale-order-group-delivery-address-change"',
         'onChange="action-sale-order-group-delivery-address-change,action-lvme-transport-cout-defaut"'),
         'onChange="action-sale-order-method-on-line-change,action-lvme-commande-client-attrs-somme"',
         'onChange="action-sale-order-method-on-line-change,action-lvme-transport-recalcul,action-lvme-commande-client-attrs-somme"'),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL;
--    c) coût port/kg modifiable (lignes recalculées) et case « Transport inclus dans les prix »
UPDATE meta_view
   SET xml = replace(xml,
         '<field name="coutPortKg" title="Coût port/kg" colSpan="4" x-scale="2"/>',
         '<field name="coutPortKg" title="Coût port/kg" colSpan="4" x-scale="2" readonlyIf="statusSelect &gt; 2 &amp;&amp; !orderBeingEdited" onChange="action-lvme-transport-cout-modifie,action-lvme-commande-client-attrs-somme"/>'
         || '<field name="transportInclusPrix" colSpan="8" widget="boolean-switch" readonlyIf="statusSelect &gt; 2 &amp;&amp; !orderBeingEdited" onChange="action-lvme-transport-recalcul,action-lvme-commande-client-attrs-somme"/>'),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL;

-- 4. Fiche ligne de commande : coût port/kg (modifiable) et surcoût ventilé
UPDATE meta_view
   SET xml = replace(xml,
         '<field name="prixRevientNet" title="P.R. net" readonly="true" hideIf="product == null" colSpan="1" widget="Decimal" x-scale="2"/>',
         '<field name="prixRevientNet" title="P.R. net" readonly="true" hideIf="product == null" colSpan="1" widget="Decimal" x-scale="2" help="(PR + frais de stockage) × (1 + (RFA + commission) / 100) + coût port/kg"/>'
         || '<field name="coutPortKg" title="Port/kg" hideIf="product == null" colSpan="1" widget="Decimal" x-scale="2" onChange="action-method-sale-order-line-compute-pr-net,action-method-sale-order-line-recompute-marge-with-pr-net"/>'
         || '<field name="surcoutTransport" title="Surcoût transp." readonly="true" showIf="surcoutTransport &gt; 0" colSpan="1" widget="Decimal" x-scale="2"/>'),
       version = version + 1
 WHERE name = 'sale-order-line-form' AND module IS NULL
   AND xml NOT LIKE '%name="coutPortKg"%';

-- 5. Fiche société : les deux tarifs, à côté des frais de congélation
--    (copie en administration de la fiche précalculée par Axelor)
DELETE FROM meta_view WHERE name = 'company-form' AND module IS NULL;
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, computed, extension, xml)
SELECT nextval('meta_view_seq'), 0, now(), 'company-form', v.title, 'form', v.model, 30, false, false,
       regexp_replace(v.xml,
         '(<field name="fraisCongelation"[^>]*/>)',
         '\1<field name="tarifTransportKg" colSpan="6" widget="Decimal" x-scale="2"/><field name="tarifTransportCorseKg" colSpan="6" widget="Decimal" x-scale="2"/>')
  FROM (SELECT title, model, xml FROM meta_view
         WHERE name = 'company-form' AND module IS NOT NULL AND extension IS NOT TRUE
         ORDER BY computed IS TRUE DESC, priority DESC LIMIT 1) v;

COMMIT;

-- Contrôle attendu : 0.4200 | 0.5500 | 4 | t | t | 4 | t | t  (4 = les 3 listes de lignes + la case)
SELECT (SELECT max(tarif_transport_kg) FROM base_company) AS standard,
       (SELECT max(tarif_transport_corse_kg) FROM base_company) AS corse,
       (SELECT count(*) FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-transport-%') AS actions,
       (SELECT xml LIKE '%action-lvme-transport-cout-defaut%' FROM meta_view WHERE module IS NULL AND name = 'sale-order-form') AS cde_client,
       (SELECT xml LIKE '%name="transportInclusPrix"%' AND xml NOT LIKE '%TransportBtn%' FROM meta_view WHERE module IS NULL AND name = 'sale-order-form') AS cde_case,
       (SELECT (length(xml) - length(replace(xml, 'action-lvme-transport-recalcul,action-lvme-commande', ''))) / 51 FROM meta_view WHERE module IS NULL AND name = 'sale-order-form') AS cde_lignes,
       (SELECT xml LIKE '%name="coutPortKg"%' FROM meta_view WHERE module IS NULL AND name = 'sale-order-line-form') AS ligne,
       (SELECT xml LIKE '%tarifTransportCorseKg%' FROM meta_view WHERE module IS NULL AND name = 'company-form') AS societe;
