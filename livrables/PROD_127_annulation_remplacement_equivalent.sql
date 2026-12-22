-- PROD_127 : recette, remarque 4 (« Comment annuler une commande sans stock ou changer le produit pour un
-- équivalent dispo ? ») et REC-038 (« Remplacer par équivalent » avec trace). Validé le 22/12/2026.
--   1. Modifier une commande confirmée : option native d'Axelor activée (bouton « Modifier la commande », puis
--      « Valider les changements » qui met à jour le BL prévu et les colis réservés).
--   2. Annuler une commande confirmée sans stock : bouton « Annuler la commande » (rien de livré ni facturé),
--      motif obligatoire ; ses BL prévus sont annulés, les colis réservés sur les lots sont libérés.
--      Java : LvmeAnnulationCommandeController / LvmeAnnulationCommandeService.
--   3. Remplacer par équivalent : bouton sur la ligne de commande ; liste des lots disponibles (stock réel ou
--      flottant) des articles de même racine de code (8 premiers caractères) ou de même sous-famille ; la ligne
--      prend l'article et le lot choisis, le prix négocié est gardé, la trace va dans « Remplacements »
--      (champ lvmeRemplacement, créé au démarrage du serveur).
-- Le bouton du remplacement s'ouvre par js/lvme.js (comme « Sélect Arrivage »). Aucune règle de calcul modifiée :
-- PR, frais de congélation et marge se recalculent avec le nouveau lot par les actions existantes.
-- Relançable. À lancer AVANT le redémarrage du serveur (le nouveau code Java est nécessaire pour l'annulation).

BEGIN;

-- 1. option native « Modifier la commande »
UPDATE studio_app_sale SET allow_pending_order_modification = true
 WHERE allow_pending_order_modification IS DISTINCT FROM true;

-- 2a. motifs d'annulation des commandes clients
INSERT INTO base_cancel_reason (id, version, created_on, name, application_type, free_text)
SELECT nextval('base_cancel_reason_seq'), 0, now(), m.name, 'com.axelor.apps.sale.db.SaleOrder', m.libre
FROM (VALUES ('Rupture de stock / produit indisponible', false), ('Annulation client', false),
             ('Erreur de saisie', false), ('Autre motif (préciser)', true)) AS m(name, libre)
WHERE NOT EXISTS (SELECT 1 FROM base_cancel_reason c
                  WHERE c.name = m.name AND c.application_type = 'com.axelor.apps.sale.db.SaleOrder');

-- 2b. fenêtre du motif et actions
DELETE FROM meta_view WHERE module IS NULL
  AND name IN ('lvme-commande-annulation-form', 'lvme-selection-equivalent-grid');
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, xml, extension, computed) VALUES
(nextval('meta_view_seq'), 0, now(), 'lvme-commande-annulation-form', 'Annulation de la commande', 'form',
 'com.axelor.apps.sale.db.SaleOrder', 30,
$x$<form name="lvme-commande-annulation-form" title="Annulation de la commande" model="com.axelor.apps.sale.db.SaleOrder" width="large">
  <panel name="mainPanel">
    <field name="saleOrderSeq" title="Commande" readonly="true" colSpan="4"/>
    <field name="clientPartner" title="Client" readonly="true" colSpan="8" canView="false"/>
    <field name="cancelReason" title="Motif de l'annulation" required="true" colSpan="6" widget="SuggestBox" canNew="false" canEdit="false" domain="self.applicationType = 'com.axelor.apps.sale.db.SaleOrder'"/>
    <field name="cancelReasonStr" title="Précision (facultatif)" colSpan="6"/>
    <static name="lvmeAnnulationInfo" colSpan="12"><![CDATA[La commande passe en « Annulée » ; son BL prévu est annulé et les colis réservés sur les lots sont libérés pour les autres clients.]]></static>
    <button name="lvmeConfirmerAnnulationBtn" title="Confirmer l'annulation" css="btn-danger" colSpan="4" colOffset="8" onClick="action-lvme-commande-annulation-confirmer"/>
  </panel>
</form>$x$, false, false),
(nextval('meta_view_seq'), 0, now(), 'lvme-selection-equivalent-grid', 'Équivalents disponibles', 'grid',
 'com.axelor.apps.supplychain.db.EtatStockLot', 30,
$x$<grid name="lvme-selection-equivalent-grid" title="Équivalents disponibles" model="com.axelor.apps.supplychain.db.EtatStockLot" orderBy="productCode,arrivalDate,arrivalNumber" canNew="false" canEdit="false" canDelete="false" css="lvme-gescom-liste">
  <!-- LVME (remarque 4 / REC-038) : « Remplacer par équivalent » de la ligne de commande client ; lots disponibles
    (stock réel ou flottant) des articles de même racine de code ou de même sous-famille -->
  <field name="productCode" title="Article" width="100"/>
  <field name="productName" title="Désignation" width="190"/>
  <field name="natureLabel" title="Nature" width="70"/>
  <field name="arrivalNumber" title="Arrivage" width="70"/>
  <field name="supplierName" title="Fournisseur" width="120"/>
  <field name="origine" title="Origine" width="80"/>
  <field name="conditionnement" title="Conditionnement" width="100"/>
  <field name="stockLocation" title="Frigo" width="80"/>
  <field name="lotNumber" title="N° Lot" width="100"/>
  <field name="dluo" title="D.D.M" width="80"/>
  <field name="prixRevient" title="Prix Revient" x-scale="2" width="70"/>
  <field name="dispoQty" title="Poids Dispo" x-scale="0" width="70"/>
  <field name="nbColisDispo" title="Colis Dispo" x-scale="0" width="70">
    <hilite background="warning" if="true"/>
  </field>
</grid>$x$, false, false);

DELETE FROM meta_action WHERE module IS NULL AND (name LIKE 'action-lvme-commande-annulation%'
  OR name LIKE 'action-lvme-ligne-cde-equiv%');
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-commande-annulation', 'action-group', NULL,
$x$<action-group name="action-lvme-commande-annulation">
  <action name="action-lvme-commande-annulation-verifier"/>
  <action name="action-lvme-commande-annulation-vue"/>
</action-group>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-commande-annulation-verifier', 'action-method', NULL,
$x$<action-method name="action-lvme-commande-annulation-verifier">
  <call class="com.axelor.apps.supplychain.web.LvmeAnnulationCommandeController" method="verifier"/>
</action-method>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-commande-annulation-vue', 'action-view', 'com.axelor.apps.sale.db.SaleOrder',
$x$<action-view name="action-lvme-commande-annulation-vue" title="Annulation de la commande" model="com.axelor.apps.sale.db.SaleOrder">
  <view type="form" name="lvme-commande-annulation-form"/>
  <view-param name="popup" value="reload"/>
  <view-param name="show-toolbar" value="false"/>
  <view-param name="show-confirm" value="false"/>
  <view-param name="popup-save" value="false"/>
  <view-param name="forceEdit" value="true"/>
  <context name="_showRecord" expr="eval: __this__.id"/>
</action-view>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-commande-annulation-confirmer', 'action-method', NULL,
$x$<action-method name="action-lvme-commande-annulation-confirmer">
  <call class="com.axelor.apps.supplychain.web.LvmeAnnulationCommandeController" method="annuler"/>
</action-method>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-equiv-group', 'action-group', NULL,
$x$<action-group name="action-lvme-ligne-cde-equiv-group">
  <!-- 1. trace + prix négocié mémorisé + nouvel article ; 2. actions existantes du changement d'article ;
       3. lot choisi pris comme avec « Sélect Arrivage » ; 4. prix négocié remis -->
  <action name="action-lvme-ligne-cde-equiv-article"/>
  <action name="action-lvme-ligne-cde-reinit-article"/>
  <action name="action-method-sale-order-line-persist-lot-selection"/>
  <action name="action-sale-order-line-method-get-product-information"/>
  <action name="action-method-sale-order-line-copy-taux-from-sale-order"/>
  <action name="action-lvme-ligne-cde-taux-tva"/>
  <action name="action-lvme-ligne-cde-equiv-lot"/>
  <action name="action-lvme-ligne-cde-group-sel-arrivage"/>
  <action name="action-lvme-ligne-cde-equiv-prix"/>
  <action name="action-sale-order-line-method-onchange-price"/>
  <action name="action-method-sale-order-line-recompute-marge-with-pr-net"/>
  <action name="action-lvme-ligne-cde-equiv-vider"/>
</action-group>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-equiv-article', 'action-attrs', NULL,
$x$<action-attrs name="action-lvme-ligne-cde-equiv-article">
  <attribute name="value" for="$equivPrix" expr="eval: price"/>
  <attribute name="value" for="lvmeRemplacement" expr="eval: def e = selEquivalent?.id ? __repo__(com.axelor.apps.supplychain.db.EtatStockLot).find(selEquivalent.id as Long) : null; if (!e) { return lvmeRemplacement }; def t = java.time.LocalDateTime.now().format(java.time.format.DateTimeFormatter.ofPattern('dd/MM/yyyy HH:mm')) + ' - ' + (__user__?.name ?: '') + ' : ' + (product?.code ?: '') + (lvmeLots ? ' (lot ' + lvmeLots + ')' : '') + ' remplacé par ' + (e.productCode ?: '') + ' (lot ' + (e.lotNumber ?: '') + ')' + (motifRemplacement ? ' - motif : ' + motifRemplacement : ''); lvmeRemplacement ? lvmeRemplacement + '\n' + t : t"/>
  <attribute name="value" for="product" expr="eval: def e = selEquivalent?.id ? __repo__(com.axelor.apps.supplychain.db.EtatStockLot).find(selEquivalent.id as Long) : null; e?.product ? __repo__(com.axelor.apps.base.db.Product).find(e.product.id) : product"/>
</action-attrs>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-equiv-lot', 'action-attrs', NULL,
$x$<action-attrs name="action-lvme-ligne-cde-equiv-lot">
  <attribute name="value" for="$selArrivage" expr="eval: selEquivalent"/>
</action-attrs>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-equiv-prix', 'action-attrs', NULL,
$x$<action-attrs name="action-lvme-ligne-cde-equiv-prix">
  <!-- prix négocié avec le client gardé (validé le 22/12/2026) -->
  <attribute name="value" for="price" expr="eval: equivPrix != null ? equivPrix : price"/>
</action-attrs>$x$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-ligne-cde-equiv-vider', 'action-attrs', NULL,
$x$<action-attrs name="action-lvme-ligne-cde-equiv-vider">
  <attribute name="value" for="$selEquivalent" expr="eval: null"/>
  <attribute name="value" for="$motifRemplacement" expr="eval: null"/>
  <attribute name="value" for="$equivPrix" expr="eval: null"/>
</action-attrs>$x$, false, false, 0);

-- 2c. bouton « Annuler la commande » sur la fiche commande client (commande confirmée, hors modification)
UPDATE meta_view SET xml = regexp_replace(xml,
  '(<button [^>]*name="editOrderBtn"[^>]*/>)',
  E'\\1\n      <button name="lvmeAnnulerCommandeBtn" title="Annuler la commande" showIf="statusSelect == 3 &amp;&amp; !orderBeingEdited" colSpan="12" css="btn-danger" icon="x" onClick="action-lvme-commande-annulation"/>'),
  updated_on = now(), version = COALESCE(version, 0) + 1
WHERE name = 'sale-order-form' AND module IS NULL AND xml NOT LIKE '%lvmeAnnulerCommandeBtn%';

-- 3. ligne de commande : bouton « Remplacer par équivalent », motif, liste cachée des équivalents, trace
UPDATE meta_view SET xml = regexp_replace(xml,
  '(<button [^>]*name="lvmeHistoriquePrixBtn"[^>]*/>)',
  E'\\1\n        <button name="lvmeRemplacerEquivalentBtn" title="Remplacer par équivalent" css="lvme-btn-lilas" showIf="product" onClick="action-lvme-ligne-cde-equiv-vider"/>\n'
  || E'        <field name="$motifRemplacement" title="Motif du remplacement" type="string" showIf="product" placeholder="Motif (facultatif)"/>\n'
  || E'        <field name="$selEquivalent" title="Équivalents disponibles" type="many-to-one" target="com.axelor.apps.supplychain.db.EtatStockLot" target-name="lotNumber" css="lvme-sel-equivalent-cache" canNew="false" canEdit="false" canView="false" grid-view="lvme-selection-equivalent-grid" '
  || 'domain="self.lotArchive IS NOT TRUE AND (self.nbColisDispo &gt; 0 OR self.dispoQty &gt; 0) AND self.product != :product AND (substring(self.productCode, 1, 8) = (SELECT substring(p.code, 1, 8) FROM Product p WHERE p = :product) OR self.productCategory = (SELECT p.productCategory FROM Product p WHERE p = :product))" '
  || E'onChange="action-lvme-ligne-cde-equiv-group"/>\n'
  || E'        <field name="$equivPrix" type="decimal" hidden="true"/>\n'
  || E'        <field name="lvmeRemplacement" title="Remplacements" readonly="true" showIf="lvmeRemplacement" widget="text"/>'),
  updated_on = now(), version = COALESCE(version, 0) + 1
WHERE name = 'sale-order-line-form' AND module IS NULL AND xml NOT LIKE '%lvmeRemplacerEquivalentBtn%';

COMMIT;

-- Contrôle : t | 4 | 2 | 9 | 1 | 1
SELECT (SELECT allow_pending_order_modification FROM studio_app_sale LIMIT 1) AS modifier_commande,
       (SELECT count(*) FROM base_cancel_reason WHERE application_type = 'com.axelor.apps.sale.db.SaleOrder'
          AND name IN ('Rupture de stock / produit indisponible', 'Annulation client', 'Erreur de saisie',
                       'Autre motif (préciser)')) AS motifs,
       (SELECT count(*) FROM meta_view WHERE module IS NULL
          AND name IN ('lvme-commande-annulation-form', 'lvme-selection-equivalent-grid')) AS vues,
       (SELECT count(*) FROM meta_action WHERE module IS NULL AND (name LIKE 'action-lvme-commande-annulation%'
          OR name LIKE 'action-lvme-ligne-cde-equiv%')) AS actions,
       (SELECT count(*) FROM meta_view WHERE name = 'sale-order-form' AND module IS NULL
          AND xml LIKE '%lvmeAnnulerCommandeBtn%') AS bouton_annuler,
       (SELECT count(*) FROM meta_view WHERE name = 'sale-order-line-form' AND module IS NULL
          AND xml LIKE '%lvmeRemplacerEquivalentBtn%') AS bouton_remplacer;
