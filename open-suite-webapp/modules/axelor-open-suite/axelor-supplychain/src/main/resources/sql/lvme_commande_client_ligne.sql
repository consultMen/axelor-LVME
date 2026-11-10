-- =====================================================================
-- LVME : vue lvme_commande_client_ligne (modèle Axelor CommandeClientLigne), écran « Commandes Clients » (boutons
-- Cdes client / Lot et Cdes client / produit des lignes d'arrivage et de commande). Une ligne par ligne de commande
-- client vendue (article, non annulée, hors modèle), avec les colonnes de l'écran : n° d'arrivage et de lot calculés
-- comme les colonnes N° Arrivage / N° Lot de la ligne de commande. Sans les autres colonnes calculées de la ligne
-- (disponibilité, B.L.…), qu'Axelor calcule pour chaque ligne lue : avec l'historique GESCOM (400 000 lignes), 5 s par
-- recherche.
--
-- Déploiement : exécuter AVANT le premier démarrage d'Axelor avec le modèle CommandeClientLigne, sinon Hibernate
-- crée une table du même nom.
-- =====================================================================

DROP VIEW IF EXISTS lvme_commande_client_ligne;
CREATE VIEW lvme_commande_client_ligne AS
SELECT l.id                                AS id,
       0                                   AS version,
       false                               AS archived,
       NULL::bigint                        AS created_by,
       now()                               AS created_on,
       NULL::bigint                        AS updated_by,
       NULL::timestamp without time zone   AS updated_on,
       NULL::character varying             AS import_id,
       NULL::character varying             AS import_origin,
       NULL::character varying             AS process_instance_id,
       NULL::jsonb                         AS attrs,
       l.id                                AS sale_order_line_id,
       s.id                                AS sale_order_id,
       l.sequence                          AS sequence,
       s.sale_order_seq                    AS order_seq,
       s.status_select                     AS status_select,
       COALESCE(s.order_date, s.creation_date) AS order_date,
       s.estimated_delivery_date           AS delivery_date,
       s.client_partner                    AS client_id,
       c.partner_seq                       AS client_code,
       c.name                              AS client_name,
       s.commercial                        AS commercial_id,
       u.name                              AS commercial_name,
       l.product                           AS product_id,
       pr.code                             AS product_code,
       lots.arrivages                      AS arrivages,
       lots.lots                           AS lots,
       l.prix_revient                      AS prix_revient,
       l.price                             AS price,
       l.prix_revient_net                  AS prix_revient_net,
       l.price_discounted                  AS price_discounted,
       l.sub_margin_rate                   AS sub_margin_rate,
       l.nb_colis                          AS nb_colis,
       l.poids_par_colis                   AS poids_par_colis,
       l.qty                               AS qty
FROM sale_sale_order_line l
JOIN sale_sale_order s ON s.id = l.sale_order
LEFT JOIN base_partner c ON c.id = s.client_partner
LEFT JOIN auth_user u ON u.id = s.commercial
LEFT JOIN base_product pr ON pr.id = l.product
-- lots vendus et arrivages d'origine (comme lvmeLots / lvmeArrivages)
LEFT JOIN LATERAL (
  SELECT string_agg(DISTINCT tn.tracking_number_seq, ', ') AS lots,
         string_agg(DISTINCT m.stock_move_seq, ', ')        AS arrivages
  FROM supplychain_sale_order_line_lot ll
  JOIN stock_tracking_number tn ON tn.id = ll.tracking_number
  LEFT JOIN stock_stock_move_line sml ON sml.id = tn.origin_stock_move_line
  LEFT JOIN stock_stock_move m ON m.id = sml.stock_move
  WHERE ll.sale_order_line = l.id
) lots ON true
WHERE s.template = false AND s.status_select <> 5 AND l.product IS NOT NULL;
