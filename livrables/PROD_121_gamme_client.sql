-- =====================================================================
-- PROD étape 121 : écran Ventes > Gamme client (09/11/2026)
--   Gamme client reprise de GESCOM (ARTICLES_GAMME, MIG_14) : filtres client, article, date d'entrée dans la gamme ;
--   liste en consultation (client, article, désignation, date, prix brut, prix de vente, prix de revient, quantité,
--   unité, opérateur), présentée comme Prix négociés.
-- Prérequis : MIG_14 ; code avec le modèle GammeClient (recompiler). À lancer depuis la racine du dépôt, Tomcat
-- arrêté, puis redémarrer. Sources : livrables/ui/lvme-gamme-client-search-form.xml, lvme-gamme-client-grid.xml.
-- Relançable.
-- =====================================================================
\set fGamme `cat livrables/ui/lvme-gamme-client-search-form.xml`
SELECT set_config('lvme.fGamme', :'fGamme', false) IS NOT NULL AS fiche_lue;
\set gGamme `cat livrables/ui/lvme-gamme-client-grid.xml`
SELECT set_config('lvme.gGamme', :'gGamme', false) IS NOT NULL AS liste_lue;

BEGIN;

DELETE FROM meta_view WHERE module IS NULL AND name IN ('lvme-gamme-client-search-form', 'lvme-gamme-client-grid');
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, xml, extension, computed) VALUES
(nextval('meta_view_seq'), 0, now(), 'lvme-gamme-client-search-form', 'Gamme client', 'form',
 'com.axelor.utils.db.Wizard', 20, current_setting('lvme.fGamme'), false, false),
(nextval('meta_view_seq'), 0, now(), 'lvme-gamme-client-grid', 'Gamme client', 'grid',
 'com.axelor.apps.supplychain.db.GammeClient', 20, current_setting('lvme.gGamme'), false, false);

UPDATE meta_menu SET action = NULL WHERE action IN (SELECT id FROM meta_action WHERE module IS NULL
  AND name = 'action-lvme-gamme-client-open');
DELETE FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-gamme-client-%';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-gamme-client-open', 'action-view', 'com.axelor.utils.db.Wizard',
'<action-view name="action-lvme-gamme-client-open" title="Gamme client" model="com.axelor.utils.db.Wizard">
  <view type="form" name="lvme-gamme-client-search-form"/>
  <view-param name="show-toolbar" value="false"/>
  <view-param name="forceEdit" value="true"/>
</action-view>', false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-gamme-client-refresh', 'action-attrs', NULL,
'<action-attrs name="action-lvme-gamme-client-refresh">
  <attribute name="refresh" for="gammeDashlet" expr="eval: true"/>
</action-attrs>', false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-gamme-client-dashlet', 'action-view',
 'com.axelor.apps.supplychain.db.GammeClient',
'<action-view name="action-lvme-gamme-client-dashlet" title="Gamme client" model="com.axelor.apps.supplychain.db.GammeClient">
  <view type="grid" name="lvme-gamme-client-grid"/>
  <view-param name="popup" value="true"/>
  <view-param name="forceReadonly" value="true"/>
  <domain>(:_client = 0 OR self.client.id = :_client)
    AND (:_prod = 0 OR self.product.id = :_prod)
    AND (:_df = false OR self.dateEntree BETWEEN :_du AND :_au)</domain>
  <context name="_client" expr="eval: (client?.id ?: 0) as Long"/>
  <context name="_prod" expr="eval: (produit?.id ?: 0) as Long"/>
  <context name="_df" expr="eval: dateDu != null || dateAu != null"/>
  <context name="_du" expr="eval: dateDu ? java.time.LocalDate.parse(dateDu.toString().substring(0, 10)) : java.time.LocalDate.of(1900, 1, 1)"/>
  <context name="_au" expr="eval: dateAu ? java.time.LocalDate.parse(dateAu.toString().substring(0, 10)) : java.time.LocalDate.of(2999, 12, 31)"/>
</action-view>', false, false, 0);

DELETE FROM meta_menu WHERE name = 'lvme-menu-gamme-client';
INSERT INTO meta_menu (id, version, created_on, name, title, parent, action, order_seq, hidden, left_menu, mobile_menu, priority)
SELECT nextval('meta_menu_seq'), 0, now(), 'lvme-menu-gamme-client', 'Gamme client',
  (SELECT id FROM meta_menu WHERE name = 'sc-root-sale' ORDER BY id LIMIT 1),
  (SELECT id FROM meta_action WHERE module IS NULL AND name = 'action-lvme-gamme-client-open'),
  coalesce((SELECT order_seq + 1 FROM meta_menu WHERE name = 'lvme-menu-reservations'), 1014), false, true, false, 0;

COMMIT;

-- contrôle : 2 | 3 | 1
SELECT (SELECT count(*) FROM meta_view WHERE module IS NULL AND name LIKE 'lvme-gamme-client-%') AS vues,
  (SELECT count(*) FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-gamme-client-%') AS actions,
  (SELECT count(*) FROM meta_menu WHERE name = 'lvme-menu-gamme-client' AND action IS NOT NULL) AS menu;
