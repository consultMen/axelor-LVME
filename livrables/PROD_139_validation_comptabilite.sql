-- PROD_139 : rôle de la comptabilité (recette, remarques 12, 16 et 17 d'Isabelle, 23/12/2026)
--   Groupe « Comptabilité » (code COMPTA) : la comptable (Valérie) y est rattachée à la main
--   (Administration > Utilisateurs > Groupe). Les droits ci-dessous valent pour COMPTA et Admins.
--   Remarque 17 (encours) : le bouton « Déblocage manuel » d'une commande bloquée pour dépassement
--     d'encours n'est visible que par la compta (et refusé aux autres s'il est déclenché autrement).
--     Menu Facturation > « Commandes bloquées (encours) ».
--   Remarque 16 (factures) : « Valider » et « Ventiler » une facture ou un avoir client sont réservés
--     à la compta. Menu Facturation > « Factures clients à valider ».
--   Remarque 12 (fiches clients) : un nouveau client créé depuis sa fiche reçoit un blocage de vente
--     « Fiche client à valider » (blocage standard Axelor : ses devis ne peuvent pas être finalisés).
--     La compta valide la fiche en supprimant ce blocage (onglet Blocages), modifiable par elle seule.
--     Les clients existants (repris de GESCOM) ne sont pas concernés.
--     Menu Facturation > « Fiches clients à valider ».
--   Les 3 menus ne sont visibles que par COMPTA et Admins.
-- Relançable. Pas de redémarrage nécessaire (F5).

BEGIN;

-- 0. Numérotation des tiers (T0001…) : le compteur ne doit pas redonner un numéro déjà pris,
--    sinon la création d'un client échoue (« violation de contrainte unique »).
UPDATE base_sequence_version v
   SET next_num = x.prochain, version = v.version + 1
  FROM (SELECT coalesce(max(substring(partner_seq FROM 2)::int), 0) + 1 AS prochain
          FROM base_partner WHERE partner_seq ~ '^T[0-9]+$') x,
       base_sequence s
 WHERE v.sequence = s.id AND s.code_select = 'partner' AND s.prefixe = 'T'
   AND v.next_num < x.prochain;

-- 1. Groupe et motif de blocage
INSERT INTO auth_group (id, version, created_on, code, name, navigation, technical_staff, is_client, is_supplier)
SELECT nextval('auth_group_seq'), 0, now(), 'COMPTA', 'Comptabilité', 'visible', false, false, false
WHERE NOT EXISTS (SELECT 1 FROM auth_group WHERE code = 'COMPTA');

INSERT INTO base_stop_reason (id, version, created_on, code, name)
SELECT nextval('base_stop_reason_seq'), 0, now(), 'FICHE_A_VALIDER', 'Fiche client à valider'
WHERE NOT EXISTS (SELECT 1 FROM base_stop_reason WHERE code = 'FICHE_A_VALIDER');

-- 2. Actions (les menus qui les utilisent sont recréés au point 6)
DELETE FROM meta_menu_groups WHERE meta_menu_id IN (SELECT id FROM meta_menu WHERE module IS NULL AND name LIKE 'lvme-menu-compta-%');
DELETE FROM meta_menu WHERE module IS NULL AND name LIKE 'lvme-menu-compta-%';
DELETE FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-compta-%';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom, priority) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-flag', 'action-attrs', NULL,
$X$<action-attrs name="action-lvme-compta-flag">
  <attribute name="value" for="$lvmeCompta" expr="eval: __user__.group?.code in ['admins', 'COMPTA']"/>
</action-attrs>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-requis', 'action-validate', NULL,
$X$<action-validate name="action-lvme-compta-requis">
  <error message="Seule la comptabilité peut débloquer une commande bloquée pour dépassement d'encours." if="!(__user__.group?.code in ['admins', 'COMPTA'])"/>
</action-validate>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-requis-facture', 'action-validate', NULL,
$X$<action-validate name="action-lvme-compta-requis-facture">
  <error message="Seule la comptabilité peut valider ou ventiler une facture client." if="operationTypeSelect in [3, 4] &amp;&amp; !(__user__.group?.code in ['admins', 'COMPTA'])"/>
</action-validate>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-fiche-client-creation', 'action-record', 'com.axelor.apps.base.db.Partner',
$X$<action-record name="action-lvme-compta-fiche-client-creation" model="com.axelor.apps.base.db.Partner">
  <field name="blockingList" if="id == null &amp;&amp; isCustomer &amp;&amp; __user__.activeCompany != null" expr="eval: (blockingList ?: []) + [new com.axelor.apps.base.db.Blocking(blockingSelect: 5, blockingToDate: java.time.LocalDate.of(2099, 12, 31), blockingReason: __repo__(com.axelor.apps.base.db.StopReason).all().filter('self.code = ?', 'FICHE_A_VALIDER').fetchOne(), companySet: [__user__.activeCompany] as Set, blockingByUser: __user__)]"/>
</action-record>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-fiche-client-attrs', 'action-attrs', NULL,
$X$<action-attrs name="action-lvme-compta-fiche-client-attrs">
  <attribute name="readonly" for="blockingList" expr="eval: !(__user__.group?.code in ['admins', 'COMPTA'])"/>
</action-attrs>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-cdes-bloquees', 'action-view', 'com.axelor.apps.sale.db.SaleOrder',
$X$<action-view name="action-lvme-compta-cdes-bloquees" title="Commandes bloquées (encours)" model="com.axelor.apps.sale.db.SaleOrder">
  <view type="grid" name="sale-order-grid"/>
  <view type="form" name="sale-order-form"/>
  <domain>self.blockedOnCustCreditExceed = true AND self.manualUnblock IS NOT TRUE AND self.statusSelect IN (1, 2)</domain>
  <context name="_internalUser" expr="eval: __user__.id"/>
  <context name="todayDate" expr="eval: __config__.date"/>
</action-view>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-factures-a-valider', 'action-view', 'com.axelor.apps.account.db.Invoice',
$X$<action-view name="action-lvme-compta-factures-a-valider" title="Factures clients à valider" model="com.axelor.apps.account.db.Invoice">
  <view type="grid" name="invoice-grid"/>
  <view type="form" name="invoice-form"/>
  <domain>self.operationTypeSelect IN (3, 4) AND self.statusSelect IN (1, 2)</domain>
  <context name="_operationTypeSelect" expr="eval:3"/>
  <context name="todayDate" expr="eval:__config__.date"/>
</action-view>$X$, false, false, 0),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-compta-fiches-a-valider', 'action-view', 'com.axelor.apps.base.db.Partner',
$X$<action-view name="action-lvme-compta-fiches-a-valider" title="Fiches clients à valider" model="com.axelor.apps.base.db.Partner">
  <view type="grid" name="partner-grid"/>
  <view type="form" name="partner-form"/>
  <domain>self.id IN (SELECT b.partner.id FROM Blocking b WHERE b.blockingReason.code = 'FICHE_A_VALIDER' AND b.blockingToDate &gt;= CURRENT_DATE)</domain>
</action-view>$X$, false, false, 0);

-- 3. Fiche commande client : bouton « Déblocage manuel » réservé à la compta (remarque 17)
UPDATE meta_view
   SET xml = replace(replace(replace(xml,
         'showIf="blockedOnCustCreditExceed == true &amp;&amp; manualUnblock == false" colSpan="4" css="btn-custom" onClick="action-sale-order-manual-unblock"/>',
         'showIf="blockedOnCustCreditExceed == true &amp;&amp; manualUnblock == false &amp;&amp; $lvmeCompta" colSpan="4" css="btn-custom" onClick="action-lvme-compta-requis,action-sale-order-manual-unblock"/>'),
         '<field name="manualUnblock" hidden="true"/>',
         '<field name="manualUnblock" hidden="true"/>' || chr(10) || '      <field name="$lvmeCompta" type="boolean" hidden="true"/>'),
         'onLoad="action-group-supplychain-saleorder-onload,action-lvme-commande-client-attrs-somme"',
         'onLoad="action-group-supplychain-saleorder-onload,action-lvme-commande-client-attrs-somme,action-lvme-compta-flag"'),
       version = version + 1
 WHERE name = 'sale-order-form' AND module IS NULL
   AND xml NOT LIKE '%$lvmeCompta%';

-- 4. Fiche tiers : blocage « Fiche client à valider » à la création, blocages modifiables par la compta seule (remarque 12)
UPDATE meta_view
   SET xml = replace(replace(replace(xml, ',action-lvme-compta-fiche-client-attrs"', '"'),
         'onLoad="crm-action-group-partner-onload"',
         'onLoad="crm-action-group-partner-onload,action-lvme-compta-fiche-client-attrs"'),
         'onSave="crm-action-partner-group-onsave"',
         'onSave="action-lvme-compta-fiche-client-creation,crm-action-partner-group-onsave"'),
       version = version + 1
 WHERE name = 'partner-form' AND module IS NULL
   AND xml NOT LIKE '%action-lvme-compta-fiche-client-creation%';

-- 4 bis. Même chose sur la « fiche client » (partner-customer-form), ouverte par Ventes > Clients :
--    copie en administration de la fiche précalculée par Axelor, avec les deux actions ajoutées.
DELETE FROM meta_view WHERE name = 'partner-customer-form' AND module IS NULL;
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, computed, extension, xml)
SELECT nextval('meta_view_seq'), 0, now(), 'partner-customer-form', v.title, 'form', v.model, 30, false, false,
       regexp_replace(regexp_replace(v.xml,
         '(<form [^>]*?onLoad=")([^"]*)"', '\1\2,action-lvme-compta-fiche-client-attrs"'),
         '(<form [^>]*?onSave=")([^"]*)"', '\1action-lvme-compta-fiche-client-creation,\2"')
  FROM (SELECT title, model, xml FROM meta_view
         WHERE name = 'partner-customer-form' AND module IS NOT NULL AND extension IS NOT TRUE
         ORDER BY computed IS TRUE DESC, priority DESC LIMIT 1) v;

-- 5. Facture : « Valider » et « Ventiler » d'une facture client réservés à la compta (remarque 16)
--    Axelor utilise une fiche facture précalculée (modules + extensions) : on en fait une copie en
--    administration (comme sale-order-form et partner-form) où le contrôle passe avant chaque bouton.
DELETE FROM meta_view WHERE name = 'invoice-form' AND module IS NULL;
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, computed, extension, xml)
SELECT nextval('meta_view_seq'), 0, now(), 'invoice-form', v.title, 'form', v.model, 30, false, false,
       regexp_replace(regexp_replace(regexp_replace(v.xml,
         '(<button name="validateBtn"[^>]*? onClick=")', '\1action-lvme-compta-requis-facture,'),
         '(<button name="ventilateBtn"[^>]*? onClick=")', '\1action-lvme-compta-requis-facture,'),
         '(<button name="validateAndVentilateBtn"[^>]*? onClick=")', '\1action-lvme-compta-requis-facture,')
  FROM (SELECT title, model, xml FROM meta_view
         WHERE name = 'invoice-form' AND module IS NOT NULL AND extension IS NOT TRUE
         ORDER BY computed IS TRUE DESC, priority DESC LIMIT 1) v;

-- 6. Menus Facturation, visibles par COMPTA et Admins seulement
INSERT INTO meta_menu (id, version, created_on, name, title, parent, action, order_seq, hidden, left_menu, mobile_menu, priority)
SELECT nextval('meta_menu_seq'), 0, now(), m.nom, m.titre,
  (SELECT id FROM meta_menu WHERE name = 'invoice-root' ORDER BY id LIMIT 1),
  (SELECT id FROM meta_action WHERE module IS NULL AND name = m.action),
  m.rang, false, true, false, 0
FROM (VALUES ('lvme-menu-compta-cdes-bloquees', 'Commandes bloquées (encours)', 'action-lvme-compta-cdes-bloquees', 10),
             ('lvme-menu-compta-factures', 'Factures clients à valider', 'action-lvme-compta-factures-a-valider', 20),
             ('lvme-menu-compta-fiches', 'Fiches clients à valider', 'action-lvme-compta-fiches-a-valider', 30)) m(nom, titre, action, rang);
INSERT INTO meta_menu_groups (meta_menu_id, group_id)
SELECT m.id, g.id FROM meta_menu m CROSS JOIN auth_group g
 WHERE m.module IS NULL AND m.name LIKE 'lvme-menu-compta-%' AND g.code IN ('COMPTA', 'admins');

COMMIT;

-- Contrôle attendu : t | t | 2 | 3 | 3 | 3 | 8
SELECT (SELECT count(*) = 1 FROM auth_group WHERE code = 'COMPTA') AS groupe_compta,
       (SELECT bool_or(xml LIKE '%$lvmeCompta%') FROM meta_view WHERE module IS NULL AND name = 'sale-order-form') AS bouton_deblocage,
       (SELECT count(*) FILTER (WHERE xml LIKE '%action-lvme-compta-fiche-client-creation%' AND xml LIKE '%action-lvme-compta-fiche-client-attrs%') FROM meta_view WHERE module IS NULL AND name IN ('partner-form', 'partner-customer-form')) AS fiches_tiers,
       (SELECT (length(xml) - length(replace(xml, 'action-lvme-compta-requis-facture,', ''))) / length('action-lvme-compta-requis-facture,') FROM meta_view WHERE module IS NULL AND name = 'invoice-form') AS factures,
       (SELECT count(*) FROM meta_menu WHERE module IS NULL AND name LIKE 'lvme-menu-compta-%' AND action IS NOT NULL) AS menus,
       (SELECT count(*) FROM meta_menu_groups WHERE meta_menu_id IN (SELECT id FROM meta_menu WHERE module IS NULL AND name LIKE 'lvme-menu-compta-%')) / 2 AS menus_restreints,
       (SELECT count(*) FROM meta_action WHERE module IS NULL AND name LIKE 'action-lvme-compta-%') AS actions;
