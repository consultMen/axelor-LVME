-- =====================================================================
-- MIGRATION GESCOM — étape 14 : gamme client (table ARTICLES_GAMME)
--   Pour chaque client, les articles de sa gamme : date d'entrée dans la gamme, prix de revient, prix brut, remises,
--   prix de vente, quantité, unité, opérateur (25 434 lignes, 874 clients, aucun doublon client / article).
--   Reprise dans la table lvme_gamme_client (modèle GammeClient), consultée par l'écran Ventes > Gamme client
--   (PROD_121). 8 dates « 2033 » (faute de frappe GESCOM, comme dans HIS_VTE) : remplacées par 2003. Une ligne dont
--   l'article n'existe pas dans GESCOM est reprise sans article (code GESCOM gardé dans la désignation).
-- Prérequis : MIG_00 (archive avec ARTICLES_GAMME), MIG_01, MIG_02. Table créée si besoin (avant le premier
-- démarrage du code). Tomcat arrêté. Relançable.
-- =====================================================================
\set ON_ERROR_STOP on
BEGIN;

CREATE TABLE IF NOT EXISTS lvme_gamme_client (
  id bigint PRIMARY KEY, version integer, archived boolean, import_id varchar(255) UNIQUE, import_origin varchar(255),
  process_instance_id varchar(255), attrs jsonb, created_on timestamp, updated_on timestamp, created_by bigint,
  updated_by bigint, client bigint REFERENCES base_partner (id), product bigint REFERENCES base_product (id),
  designation varchar(255), date_entree date, prix_revient numeric(20,4), prix_brut numeric(20,4),
  remise1 numeric(10,2), remise2 numeric(10,2), prix_vente numeric(20,4), quantite numeric(20,3), unite varchar(255),
  operateur varchar(255));
CREATE SEQUENCE IF NOT EXISTS lvme_gamme_client_seq INCREMENT BY 1;
CREATE INDEX IF NOT EXISTS lvme_gamme_client_client_idx ON lvme_gamme_client (client);
CREATE INDEX IF NOT EXISTS lvme_gamme_client_product_idx ON lvme_gamme_client (product);

CREATE TEMP TABLE mig_client ON COMMIT DROP AS
SELECT DISTINCT ON (upper(partner_seq)) upper(partner_seq) AS code, id FROM base_partner
WHERE is_customer AND partner_seq IS NOT NULL ORDER BY upper(partner_seq), archived NULLS FIRST, id;
CREATE TEMP TABLE mig_article ON COMMIT DROP AS
SELECT DISTINCT ON (upper(code)) upper(code) AS ref, id, name FROM base_product
WHERE code IS NOT NULL ORDER BY upper(code), (import_origin = 'GESCOM') DESC, id;

INSERT INTO lvme_gamme_client (id, version, created_on, import_id, import_origin, client, product, designation,
  date_entree, prix_revient, prix_brut, remise1, remise2, prix_vente, quantite, unite, operateur)
SELECT nextval('lvme_gamme_client_seq'), 0, now(), 'GESCOM-GAMME-' || btrim(g.idarticles_gamme), 'GESCOM', c.id, a.id,
  left(coalesce(gescom.txt(g.des1), a.name, '') ||
       CASE WHEN a.id IS NULL THEN ' (article GESCOM ' || coalesce(gescom.txt(g.ref_articles), '?') || ')' ELSE '' END, 255),
  CASE WHEN gescom.dt(g.date_creation) > current_date
       THEN gescom.dt(g.date_creation) - interval '30 years' ELSE gescom.dt(g.date_creation) END,
  NULLIF(gescom.num(g.px_revient), 0), NULLIF(gescom.num(g.pu_brut), 0), NULLIF(gescom.num(g.rem1), 0),
  NULLIF(gescom.num(g.rem2), 0), NULLIF(gescom.num(g.px_vente), 0), NULLIF(gescom.num(g.qtes), 0),
  gescom.txt(g.unite), gescom.txt(g.op)
FROM gescom.articles_gamme g
JOIN mig_client c ON c.code = upper(btrim(g.ref_client))
LEFT JOIN mig_article a ON a.ref = upper(btrim(g.ref_articles))
WHERE NOT EXISTS (SELECT 1 FROM lvme_gamme_client x WHERE x.import_id = 'GESCOM-GAMME-' || btrim(g.idarticles_gamme));

ANALYZE lvme_gamme_client;

COMMIT;

-- contrôle : 25434 | 25434 | 874 | 1
SELECT (SELECT count(*) FROM gescom.articles_gamme) AS gamme_gescom,
  (SELECT count(*) FROM lvme_gamme_client WHERE import_id LIKE 'GESCOM-GAMME-%') AS gamme_lvme,
  (SELECT count(DISTINCT client) FROM lvme_gamme_client) AS clients,
  (SELECT count(*) FROM lvme_gamme_client WHERE product IS NULL) AS sans_article;
