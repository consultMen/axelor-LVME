-- =====================================================================
-- PROD étape 122 : écran « Commandes Clients » (Cdes client / Lot et Cdes client / produit des lignes d'arrivage et
--   de commande) rapide avec l'historique GESCOM (10/11/2026). La liste lisait les lignes de commande client, dont
--   Axelor calcule les 16 colonnes calculées pour chaque ligne lue : 3 à 6 s par recherche (mesuré dans le
--   navigateur, 403 797 lignes). Elle lit maintenant la vue lvme_commande_client_ligne (modèle CommandeClientLigne) :
--   mêmes colonnes et mêmes valeurs, mêmes filtres ; 0,2 s pour la page, 1,4 s pour le total sur tout l'historique.
--   Le bouton en tête de ligne ouvre la ligne de commande (en consultation, comme le double-clic avant ; l'id de la
--   vue est celui de la ligne de commande : pas de colonne « ligne de commande », qui ferait relire chaque ligne).
-- Prérequis : code avec le modèle CommandeClientLigne (recompiler). À lancer depuis la racine du dépôt, Tomcat arrêté
-- et AVANT le premier démarrage du nouveau code (vue SQL), puis redémarrer. Source : livrables/ui/cdes-client-lignes-grid.xml.
-- Relançable.
-- =====================================================================
\i open-suite-webapp/modules/axelor-open-suite/axelor-supplychain/src/main/resources/sql/lvme_commande_client_ligne.sql

\set gLignes `cat livrables/ui/cdes-client-lignes-grid.xml`
SELECT set_config('lvme.gLignes', :'gLignes', false) IS NOT NULL AS liste_lue;

BEGIN;

UPDATE meta_view SET xml = current_setting('lvme.gLignes'), model = 'com.axelor.apps.supplychain.db.CommandeClientLigne',
  updated_on = now(), version = COALESCE(version, 0) + 1
WHERE module IS NULL AND name = 'lvme-cdes-client-lignes-grid';

DELETE FROM meta_action WHERE module IS NULL AND name IN ('action-lvme-cdes-client-lignes-dashlet',
  'action-lvme-cdes-client-lignes-ouvrir');
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-cdes-client-lignes-dashlet', 'action-view',
 'com.axelor.apps.supplychain.db.CommandeClientLigne',
'<action-view name="action-lvme-cdes-client-lignes-dashlet" title="Commandes clients" model="com.axelor.apps.supplychain.db.CommandeClientLigne">
  <view type="grid" name="lvme-cdes-client-lignes-grid"/>
  <view-param name="popup" value="true"/>
  <view-param name="forceReadonly" value="true"/>
  <domain>(:_produit = 0 OR self.product.id = :_produit)
    AND (:_client = 0 OR self.client.id = :_client)
    AND (:_commercial = 0 OR self.commercial.id = :_commercial)
    AND (:_lot = 0 OR self.saleOrderLine.id IN (SELECT l.saleOrderLine.id FROM SaleOrderLineLot l WHERE l.trackingNumber.id = :_lot))
    AND self.orderDate BETWEEN :_dateDu AND :_dateAu</domain>
  <context name="_produit" expr="eval: (produit?.id ?: 0) as Long"/>
  <context name="_client" expr="eval: (client?.id ?: 0) as Long"/>
  <context name="_commercial" expr="eval: (commercialFiltre?.id ?: 0) as Long"/>
  <context name="_lot" expr="eval: (lot?.id ?: 0) as Long"/>
  <context name="_dateDu" expr="eval: dateDu ? java.time.LocalDate.parse(dateDu.toString().substring(0, 10)) : java.time.LocalDate.of(1900, 1, 1)"/>
  <context name="_dateAu" expr="eval: dateAu ? java.time.LocalDate.parse(dateAu.toString().substring(0, 10)) : java.time.LocalDate.of(2999, 12, 31)"/>
</action-view>', false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-cdes-client-lignes-ouvrir', 'action-view',
 'com.axelor.apps.sale.db.SaleOrderLine',
'<action-view name="action-lvme-cdes-client-lignes-ouvrir" title="Ligne de commande" model="com.axelor.apps.sale.db.SaleOrderLine">
  <view type="form" name="sale-order-line-form"/>
  <view-param name="popup" value="true"/>
  <view-param name="forceReadonly" value="true"/>
  <context name="_showRecord" expr="eval: id"/>
</action-view>', false, false, 0);

COMMIT;

-- contrôle : liste branchée sur la vue ; nombre de lignes de vente
SELECT (SELECT model FROM meta_view WHERE module IS NULL AND name = 'lvme-cdes-client-lignes-grid') AS modele_liste,
  (SELECT count(*) FROM lvme_commande_client_ligne) AS lignes;
