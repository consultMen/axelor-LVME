-- PROD_147 : Incoterm sur les commandes d'achat (réunion du 23/12/2026)
-- Axelor n'a pas d'incoterm sur la commande d'achat (seulement sur la commande client, l'arrivage et la facture) :
-- champ PurchaseOrder.incoterm ajouté (livré avec le war), affiché à côté du « Type transport ».
-- Il est repris sur l'arrivage (s'il n'y est pas saisi) puis sur la facture fournisseur (Java, livré avec le war).
-- Sur la fiche Arrivage, le champ Incoterm (jusqu'ici dans le panneau technique masqué) est affiché à côté du
-- « Type transport ». Le réglage « Activer l'incoterm » (app Stock) doit rester coché.
-- Lancer APRÈS le déploiement du war. Relançable.

BEGIN;

-- Commande / devis d'achat : Incoterm après le Type transport
UPDATE meta_view
   SET xml = regexp_replace(xml,
         '(<field if="__config__.app.isApp\(''stock''\)" if-module="axelor-stock" name="shipmentMode" title="Type transport"[^/]*/>)',
         E'\\1\n      <field name="incoterm" title="Incoterm" colSpan="6" canEdit="false" form-view="incoterm-form" grid-view="incoterm-grid"/>'),
       version = version + 1
 WHERE name = 'purchase-order-form' AND module IS NULL
   AND xml NOT LIKE '%name="incoterm"%';

-- Arrivage : Incoterm sorti du panneau technique et affiché après le Type transport
UPDATE meta_view
   SET xml = replace(
         regexp_replace(xml, '\s*<field name="incoterm" canEdit="false" form-view="incoterm-form" grid-view="incoterm-grid"/>', ''),
         '<field name="shipmentMode" colSpan="6" title="Type transport"',
         '<field name="incoterm" title="Incoterm" colSpan="6" canEdit="false" form-view="incoterm-form" grid-view="incoterm-grid"/>
          <field name="shipmentMode" colSpan="6" title="Type transport"'),
       version = version + 1
 WHERE name = 'lvme-arrivage-form' AND module IS NULL
   AND xml LIKE '%<field name="incoterm" canEdit="false" form-view="incoterm-form" grid-view="incoterm-grid"/>%';

UPDATE studio_app_stock SET is_incoterm_enabled = true, version = version + 1 WHERE NOT coalesce(is_incoterm_enabled, false);

-- Contrôle : 1 incoterm sur la commande d'achat, 1 sur l'arrivage
SELECT name, (length(xml) - length(replace(xml, 'name="incoterm"', ''))) / length('name="incoterm"') AS nb_incoterm
  FROM meta_view WHERE name IN ('purchase-order-form', 'lvme-arrivage-form') AND module IS NULL ORDER BY name;

COMMIT;
