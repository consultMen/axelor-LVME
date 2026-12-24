-- PROD_145 : actions rapides de la réunion du 23/12/2026 (revue des corrections avec Isabelle)
--   1. Devis / commande client : boutons « Ajouter ligne depuis configurateur » et « Séparer dans un nouveau devis » masqués
--   2. Ligne de commande client : le badge natif Axelor « Réservation demandée » (réservation de stock standard,
--      non utilisée par LVME) est remplacé par un badge « Réservation » qui suit la case Réservation de la commande ;
--      réservation automatique native désactivée dans la configuration Supply chain
--   3. Fiche « Lot en stock » réorganisée : colis d'abord, puis poids (kg), avec les colis réservés
--   4. Liste « État des stocks par lots » : colonne « dont Rsv » (colis réservés, compris dans Nb colis Cdes)
--   5. Arrivages ouverts sans date de départ : date de départ de la commande fournisseur reprise
--      (les nouveaux arrivages la reprennent automatiquement : livré avec le war)
--   6. Remplacement par équivalent : le prix de vente suit le nouvel article (son prix tarif), le prix
--      négocié n'est gardé que si le nouvel article n'a pas de prix
--   7. Affacturage activé pour les tests : option « Gérer les factors », tiers FACTOR FRANCE (factor de la société),
--      clients affacturés repris du GESCOM (CLIENTS.FACTOR = 1)
-- Le champ « Colis réservés » (nbColisReserves) et la reprise de la date de départ sont livrés avec le war :
-- lancer ce script APRÈS le déploiement du war. Relançable. Redémarrage Tomcat conseillé (actions).

BEGIN;

-- ---------- 1. boutons masqués sur le devis / commande client ----------
UPDATE meta_view
   SET xml = replace(replace(xml,
         'name="addLineFromConfiguratorBtn" title=', 'name="addLineFromConfiguratorBtn" hidden="true" title='),
         'name="separateInNewQuotationBtn" title=', 'name="separateInNewQuotationBtn" hidden="true" title='),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL
   AND (xml LIKE '%name="addLineFromConfiguratorBtn" title=%' OR xml LIKE '%name="separateInNewQuotationBtn" title=%');

-- ---------- 2. badge Réservation sur la ligne ----------
DELETE FROM meta_action WHERE name = 'action-lvme-ligne-resa-badge';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, archived, priority)
VALUES (nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-resa-badge', 'action-attrs',
        'com.axelor.apps.sale.db.SaleOrderLine',
'<action-attrs name="action-lvme-ligne-resa-badge">
  <!-- LVME : badge « Réservation » de la ligne = case Réservation de la commande (PROD_145) -->
  <attribute name="value" for="$lvmeResa" expr="eval: __parent__ != null ? (__parent__.isReservation ?: false) : (__self__?.saleOrder?.isReservation ?: false)"/>
</action-attrs>', false, false, 0);

UPDATE meta_view
   SET xml = regexp_replace(xml, '(name="isQtyRequested" showTitle="false" showIf=")[^"]*(")', '\1false\2'),
       version = version + 1
 WHERE name = 'sale-order-line-form' AND module IS NULL
   AND xml ~ 'name="isQtyRequested" showTitle="false" showIf="isQtyRequested';

UPDATE meta_view
   SET xml = replace(xml,
         '<field if="__config__.app.isApp(''production'')" if-module="axelor-production" name="$productionStatus"',
         '<field name="$lvmeResa" type="boolean" showTitle="false" showIf="$lvmeResa" readonly="true" colSpan="2">
            <viewer><![CDATA[<>{$lvmeResa && <Badge bg="warning">Réservation</Badge>}</>]]></viewer>
          </field>
          <field if="__config__.app.isApp(''production'')" if-module="axelor-production" name="$productionStatus"'),
       version = version + 1
 WHERE name = 'sale-order-line-form' AND module IS NULL
   AND xml NOT LIKE '%name="$lvmeResa"%';

UPDATE meta_view
   SET xml = replace(replace(xml,
         'onLoad="action-method-sale-order-line-reload-from-db,', 'onLoad="action-lvme-ligne-resa-badge,action-method-sale-order-line-reload-from-db,'),
         'onNew="action-sale-order-line-method-onnew"', 'onNew="action-sale-order-line-method-onnew,action-lvme-ligne-resa-badge"'),
       version = version + 1
 WHERE name = 'sale-order-line-form' AND module IS NULL
   AND xml NOT LIKE '%action-lvme-ligne-resa-badge%';

UPDATE supplychain_supply_chain_config SET auto_request_reserved_qty = false, version = version + 1
 WHERE auto_request_reserved_qty;

-- ---------- 3. fiche Lot en stock ----------
UPDATE meta_view SET version = version + 1, xml =
'<form name="lvme-etat-stock-lot-form" title="Lot en stock"
  model="com.axelor.apps.supplychain.db.EtatStockLot" canNew="false" canEdit="false" canDelete="false" canSave="false">
  <panel name="lotPanel" title="Lot" readonly="true">
    <field name="product"/>
    <field name="productCategory"/>
    <field name="trackingNumber"/>
    <field name="arrivalNumber"/>
    <field name="supplier"/>
    <field name="stockLocation"/>
    <field name="natureLabel"/>
    <field name="origine" selection="lvme.origine.select"/>
    <field name="conditionnement"/>
    <field name="unit"/>
    <field name="entryDate"/>
    <field name="arrivalDate"/>
    <field name="dluo"/>
    <field name="prixRevient" title="Prix revient (€/kg)" x-scale="2"/>
  </panel>
  <!-- LVME (réunion du 23/12/2026) : colis d''abord, puis poids ; réservés compris dans commandés -->
  <panel name="colisPanel" title="Colis" readonly="true" itemSpan="2">
    <field name="nbColisIn" title="Entrés" x-scale="2"/>
    <field name="nbColisOut" title="Sortis" x-scale="2"/>
    <field name="nbColisStock" title="En stock" x-scale="2"/>
    <field name="nbColisCdes" title="Commandés" x-scale="2"/>
    <field name="nbColisReserves" title="dont réservés" x-scale="2"/>
    <field name="nbColisDispo" title="Disponibles" x-scale="2"/>
  </panel>
  <panel name="qtyPanel" title="Poids" readonly="true" itemSpan="2">
    <field name="entreeQty" title="Entré (kg)" x-scale="2"/>
    <field name="sortieQty" title="Sorti (kg)" x-scale="2"/>
    <field name="stockQty" title="En stock (kg)" x-scale="2"/>
    <field name="cdesQty" title="Commandé (kg)" x-scale="2"/>
    <field name="qtyPerColis" title="Poids d''un colis (kg)" x-scale="2"/>
    <field name="dispoQty" title="Disponible (kg)" x-scale="2"/>
    <field name="stockValue" title="Montant HT stock (€)" x-scale="2"/>
  </panel>
</form>'
 WHERE name = 'lvme-etat-stock-lot-form' AND module IS NULL;

-- ---------- 4. colonne colis réservés dans la liste ----------
UPDATE meta_view
   SET xml = replace(xml,
         '<field name="nbColisCdes" title="Nb colis Cdes" aggregate="sum" width="70" x-scale="2"/>',
         '<field name="nbColisCdes" title="Nb colis Cdes" aggregate="sum" width="70" x-scale="2"/>
  <field name="nbColisReserves" title="dont Rsv" aggregate="sum" width="65" x-scale="2"/>'),
       version = version + 1
 WHERE name = 'lvme-etat-stock-lot-grid' AND module IS NULL
   AND xml NOT LIKE '%nbColisReserves%';

-- ---------- 5. date de départ des arrivages ouverts ----------
UPDATE stock_stock_move sm
   SET supplier_shipment_date = po.supplier_shipment_date, version = sm.version + 1
  FROM stock_stock_move_purchase_order_set s
  JOIN purchase_purchase_order po ON po.id = s.purchase_order_set
 WHERE s.stock_stock_move = sm.id
   AND sm.type_select = 3 AND sm.status_select IN (1, 2)
   AND sm.supplier_shipment_date IS NULL AND po.supplier_shipment_date IS NOT NULL;

-- ---------- 6. prix du remplacement par équivalent ----------
UPDATE meta_action SET version = version + 1, xml =
'<action-attrs name="action-lvme-ligne-cde-equiv-prix">
  <!-- réunion du 23/12/2026 : le prix suit le nouvel article ; prix négocié gardé seulement s''il n''a pas de prix -->
  <attribute name="value" for="price" expr="eval: (price != null &amp;&amp; price &gt; 0) ? price : (equivPrix != null ? equivPrix : price)"/>
</action-attrs>'
 WHERE name = 'action-lvme-ligne-cde-equiv-prix' AND module IS NULL;

-- ---------- 7. affacturage ----------
UPDATE studio_app_account SET manage_factors = true, version = version + 1 WHERE NOT coalesce(manage_factors, false);

DO $$
DECLARE
  f bigint;
BEGIN
  SELECT id INTO f FROM base_partner WHERE partner_seq = 'FACTOR' LIMIT 1;
  IF f IS NULL THEN
    f := nextval('base_partner_seq');
    INSERT INTO base_partner (id, version, created_on, partner_type_select, partner_seq, name, full_name,
      simple_full_name, is_factor, is_supplier, is_customer, is_carrier, is_contact, is_prospect, is_employee,
      currency, archived)
    SELECT f, 0, now(), 1, 'FACTOR', 'FACTOR FRANCE', 'FACTOR - FACTOR FRANCE', 'FACTOR FRANCE',
      true, false, false, false, false, false, false, (SELECT currency FROM base_company ORDER BY id LIMIT 1), false;
    RAISE NOTICE 'Tiers FACTOR FRANCE créé (id %), RIB à saisir quand LVME l''aura transmis', f;
  ELSE
    UPDATE base_partner SET is_factor = true WHERE id = f;
  END IF;
  UPDATE account_account_config SET factor_partner = f, version = version + 1
   WHERE factor_partner IS DISTINCT FROM f;

  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'gescom' AND table_name = 'clients') THEN
    UPDATE base_partner p SET factorized_customer = true, version = p.version + 1
      FROM gescom.clients c
     WHERE p.import_id = 'GESCOM-CLI-' || btrim(c.clcleunik)
       AND btrim(c.factor) = '1' AND NOT coalesce(p.factorized_customer, false);
  ELSE
    RAISE NOTICE 'Pas de table gescom.clients : clients affacturés à cocher à la main (fiche client > Factor)';
  END IF;
END $$;

-- ---------- contrôles ----------
SELECT
  (SELECT count(*) FROM meta_view WHERE name = 'sale-order-form' AND module IS NULL
      AND xml LIKE '%addLineFromConfiguratorBtn" hidden="true"%' AND xml LIKE '%separateInNewQuotationBtn" hidden="true"%') AS boutons_masques,
  (SELECT count(*) FROM meta_view WHERE name = 'sale-order-line-form' AND module IS NULL
      AND xml LIKE '%name="$lvmeResa"%' AND xml LIKE '%action-lvme-ligne-resa-badge%') AS badge_resa,
  (SELECT count(*) FROM meta_view WHERE name IN ('lvme-etat-stock-lot-form', 'lvme-etat-stock-lot-grid') AND module IS NULL
      AND xml LIKE '%nbColisReserves%') AS vues_lot,
  (SELECT bool_and(manage_factors) FROM studio_app_account) AS affacturage,
  (SELECT count(*) FROM base_partner WHERE factorized_customer) AS clients_affactures;

COMMIT;
