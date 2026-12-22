-- PROD_131 : écran Ventes > Réservations (recette du 22/12/2026)
--   1. Renommé « Historique des réservations » (menu, onglet et titre de l'écran), décision de la réunion.
--   2. Erreur au clic sur une ligne de la liste « Réservé » : la liste n'avait pas de fiche (vue SQL
--      lvme_reservation_ligne). Ajout d'une fiche en lecture seule « lvme-reservation-ligne-form » . La commande
--      s'ouvre par l'icône en début de ligne (l'ouvrir depuis cette fiche bloque l'écran sous Axelor 7.4).
--   3. Écran bloqué (« Merci de patienter » 1 à 2 minutes) en fermant cette fiche : Axelor recharge la
--      liste en lisant toute la ligne de commande liée à chaque ligne réservée. Ce lien n'est utilisé nulle
--      part : la vue SQL lvme_reservation_ligne ne le renseigne plus (rechargement : 80 s -> 1 s). Sa date de
--      création valait « maintenant » à chaque lecture : Axelor croyait la ligne modifiée et rechargeait la
--      liste en boucle ; elle est maintenant vide.
-- Relançable. Pas de redémarrage nécessaire (F5).

BEGIN;

-- 1. Renommage
UPDATE meta_menu SET title = 'Historique des réservations', version = version + 1
 WHERE name = 'lvme-menu-reservations' AND module IS NULL;

UPDATE meta_action
   SET xml = replace(xml, 'name="action-lvme-reservation-open" title="Réservations"',
                          'name="action-lvme-reservation-open" title="Historique des réservations"'),
       version = version + 1
 WHERE name = 'action-lvme-reservation-open' AND module IS NULL
   AND xml LIKE '%name="action-lvme-reservation-open" title="Réservations"%';

UPDATE meta_view
   SET xml = replace(xml, 'title="Réservations"', 'title="Historique des réservations"'),
       version = version + 1
 WHERE name = 'lvme-reservation-search-form' AND module IS NULL
   AND xml LIKE '%title="Réservations"%';

-- 2. Fiche d'une ligne réservée
DELETE FROM meta_view WHERE name = 'lvme-reservation-ligne-form' AND module IS NULL;
INSERT INTO meta_view (id, version, created_on, name, title, type, model, priority, computed, extension, xml)
VALUES (nextval('meta_view_seq'), 0, now(), 'lvme-reservation-ligne-form', 'Ligne réservée', 'form',
        'com.axelor.apps.supplychain.db.ReservationLigne', 20, false, false,
$X$<form name="lvme-reservation-ligne-form" title="Ligne réservée" model="com.axelor.apps.supplychain.db.ReservationLigne" canNew="false" canEdit="false" canDelete="false" canCopy="false" width="large">
  <panel name="mainPanel" title="Ligne réservée" readonly="true">
    <field name="orderSeq" title="N° Cde" colSpan="3"/>
    <field name="orderDate" title="Date" colSpan="3"/>
    <field name="compteCode" title="Compte" colSpan="3"/>
    <field name="statusSelect" title="Statut" colSpan="3"/>
    <field name="productCode" title="Produit" colSpan="3"/>
    <field name="productName" title="Désignation" colSpan="9"/>
    <field name="lots" title="N° Lot" colSpan="3"/>
    <field name="frigo" title="Frigo" colSpan="3"/>
    <field name="ddm" title="D.D.M." colSpan="3"/>
    <field name="nbColis" title="Colis" colSpan="3" x-scale="2"/>
    <field name="qty" title="Poids (kg)" colSpan="3" x-scale="2"/>
    <field name="exTaxTotal" title="Montant HT" colSpan="3" x-scale="2"/>
    <field name="saleOrder" hidden="true"/>
    <static name="aideOuvrirStatic" colSpan="12"><![CDATA[<i>Pour ouvrir la commande : fermer cette fiche et cliquer sur l'icône en début de ligne de la liste « Réservé ».</i>]]></static>
  </panel>
</form>$X$);

UPDATE meta_action
   SET xml = replace(xml, '<view type="grid" name="lvme-reservation-ligne-grid"/>',
                          '<view type="grid" name="lvme-reservation-ligne-grid"/>' || chr(10) || '  <view type="form" name="lvme-reservation-ligne-form"/>'),
       version = version + 1
 WHERE name = 'action-lvme-reservation-lignes-dashlet' AND module IS NULL
   AND xml NOT LIKE '%lvme-reservation-ligne-form%';

-- 3. Vue SQL : lien vers la ligne de commande vidé (inutilisé, et très lent au rechargement)
DO $$
DECLARE d text;
BEGIN
  d := pg_get_viewdef('lvme_reservation_ligne'::regclass, true);
  IF position('l.id AS sale_order_line_id' IN d) > 0 OR position('now() AS created_on' IN d) > 0 THEN
    d := replace(rtrim(rtrim(d), ';'), 'l.id AS sale_order_line_id', 'NULL::bigint AS sale_order_line_id');
    d := replace(d, 'now() AS created_on', 'NULL::timestamp with time zone AS created_on');
    EXECUTE 'CREATE OR REPLACE VIEW lvme_reservation_ligne AS ' || d;
  END IF;
END $$;

-- Contrôle
SELECT (SELECT title FROM meta_menu WHERE name = 'lvme-menu-reservations' AND module IS NULL) AS menu,
       (SELECT count(*) FROM meta_view WHERE name = 'lvme-reservation-ligne-form') AS fiche,
       (SELECT xml LIKE '%lvme-reservation-ligne-form%' FROM meta_action
         WHERE name = 'action-lvme-reservation-lignes-dashlet' AND module IS NULL) AS action_ok,
       (SELECT count(*) FROM lvme_reservation_ligne WHERE en_cours) AS lignes_en_cours,
       (SELECT count(sale_order_line_id) FROM lvme_reservation_ligne) AS liens_ligne_restants;

COMMIT;
