-- PROD_129 : remet en place les 6 actions des boutons « Valider la réservation » et « Convertir en
-- commande ferme » (onglet Réservation de la commande client, REC-009). Elles avaient disparu de la base
-- locale (boutons sans effet, constaté en recette le 22/12/2026). Copie exacte de la partie « Actions »
-- de PROD_21. Relançable, sans effet si elles existent déjà. Pas de redémarrage (F5).
BEGIN;
-- ---------- Actions ----------
DELETE FROM meta_action WHERE module IS NULL AND name IN ('action-lvme-reservation-check-droits',
  'action-lvme-reservation-valider', 'action-lvme-reservation-group-valider',
  'action-lvme-reservation-confirm-convertir', 'action-lvme-reservation-convertir',
  'action-lvme-reservation-group-convertir');
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-check-droits', 'action-validate', NULL,
'<action-validate name="action-lvme-reservation-check-droits">
  <error message="Client sous contrat : seul son commercial référent peut modifier cette réservation."
    if="isReservation &amp;&amp; clientPartner?.sousContrat &amp;&amp; clientPartner?.commercial != null &amp;&amp; clientPartner.commercial.id != __user__.id"/>
</action-validate>', false, false),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-valider', 'action-record', 'com.axelor.apps.sale.db.SaleOrder',
'<action-record name="action-lvme-reservation-valider" model="com.axelor.apps.sale.db.SaleOrder">
  <field name="reservationValidatedBy" expr="eval: __user__"/>
  <field name="reservationValidatedOn" expr="eval: __datetime__"/>
</action-record>', false, false),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-group-valider', 'action-group', NULL,
'<action-group name="action-lvme-reservation-group-valider">
  <action name="action-lvme-reservation-valider"/>
  <action name="save"/>
</action-group>', false, false),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-confirm-convertir', 'action-validate', NULL,
'<action-validate name="action-lvme-reservation-confirm-convertir">
  <alert message="Convertir cette réservation en commande ferme ? Le BL pourra alors être réalisé."/>
</action-validate>', false, false),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-convertir', 'action-record', 'com.axelor.apps.sale.db.SaleOrder',
'<action-record name="action-lvme-reservation-convertir" model="com.axelor.apps.sale.db.SaleOrder">
  <field name="isReservation" expr="eval: false"/>
  <field name="reservationConvertedOn" expr="eval: __datetime__"/>
</action-record>', false, false),
(nextval('meta_action_seq'), 0, now(), 'action-lvme-reservation-group-convertir', 'action-group', NULL,
'<action-group name="action-lvme-reservation-group-convertir">
  <action name="action-lvme-reservation-check-droits"/>
  <action name="action-lvme-reservation-confirm-convertir"/>
  <action name="action-lvme-reservation-convertir"/>
  <action name="save"/>
</action-group>', false, false);

SELECT count(*) AS actions_reservation FROM meta_action WHERE module IS NULL AND name IN (
  'action-lvme-reservation-check-droits', 'action-lvme-reservation-valider',
  'action-lvme-reservation-group-valider', 'action-lvme-reservation-confirm-convertir',
  'action-lvme-reservation-convertir', 'action-lvme-reservation-group-convertir');

COMMIT;
