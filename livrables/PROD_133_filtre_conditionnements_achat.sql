-- PROD_133 : cahier de recette, remarque n° 20 (« il ne semble pas y avoir de filtre sur les conditionnements
-- produit quand on sélectionne »), conception validée le 22/12/2026 (solution A).
-- Ligne de commande d'achat (lvme-commande-achat-line-form) : le champ « Condit. » ne propose que les
-- conditionnements déjà connus pour l'article (catalogue fournisseur ou commandes d'achat passées).
-- Article sans conditionnement connu : liste complète. Case « Tous les conditionnements » (non enregistrée)
-- pour élargir la liste à un nouveau format. Aucun calcul modifié.
-- Relançable. Pas de redémarrage (F5).
BEGIN;

DELETE FROM meta_action WHERE module IS NULL AND name = 'action-lvme-achat-ligne-conditionnement-domain';
INSERT INTO meta_action (id, version, created_on, name, type, model, xml, home, is_custom) VALUES
(nextval('meta_action_seq'), 0, now(), 'action-lvme-achat-ligne-conditionnement-domain', 'action-attrs',
 'com.axelor.apps.purchase.db.PurchaseOrderLine',
'<action-attrs name="action-lvme-achat-ligne-conditionnement-domain" model="com.axelor.apps.purchase.db.PurchaseOrderLine">
  <attribute for="conditionnement" name="domain" if="!tousConditionnements" expr="self.id IN (SELECT c.conditionnement.id FROM SupplierCatalog c WHERE c.product = :product) OR self.id IN (SELECT l.conditionnement.id FROM PurchaseOrderLine l WHERE l.product = :product) OR (NOT EXISTS (SELECT c2.id FROM SupplierCatalog c2 WHERE c2.product = :product AND c2.conditionnement IS NOT NULL) AND NOT EXISTS (SELECT l2.id FROM PurchaseOrderLine l2 WHERE l2.product = :product AND l2.conditionnement IS NOT NULL))"/>
  <attribute for="conditionnement" name="domain" if="tousConditionnements" expr="self.id IS NOT NULL"/>
</action-attrs>', false, false);

DO $$
DECLARE src text; n int;
BEGIN
  SELECT xml INTO src FROM meta_view WHERE name = 'lvme-commande-achat-line-form' AND module IS NULL;
  IF src IS NULL THEN RAISE EXCEPTION 'lvme-commande-achat-line-form introuvable : arrêt'; END IF;
  -- retire toute version précédente de ce paramétrage (script relançable)
  src := regexp_replace(src, '<field name="\$tousConditionnements"[^>]*/>', '', 'g');
  src := replace(src, ' onSelect="action-lvme-achat-ligne-conditionnement-domain"', '');
  src := replace(src, '<field title="Condit." name="conditionnement" colSpan="2" ', '<field title="Condit." name="conditionnement" colSpan="3" ');
  SELECT count(*) INTO n FROM regexp_matches(src, '<field title="Condit\." name="conditionnement" colSpan="3" ', 'g');
  IF n <> 1 THEN RAISE EXCEPTION 'Champ conditionnement trouvé % fois (1 attendu) : arrêt', n; END IF;
  -- case sur 1 colonne et conditionnement sur 2 : la ligne garde ses 12 colonnes
  src := replace(src, '<field title="Condit." name="conditionnement" colSpan="3" ',
    '<field name="$tousConditionnements" title="Tous" type="boolean" colSpan="1"'
    || ' help="Cocher pour voir tous les conditionnements, pas seulement ceux déjà utilisés pour cet article"/>'
    || '<field title="Condit." name="conditionnement" colSpan="2" onSelect="action-lvme-achat-ligne-conditionnement-domain" ');
  UPDATE meta_view SET xml = src, version = COALESCE(version, 0) + 1, updated_on = now()
   WHERE name = 'lvme-commande-achat-line-form' AND module IS NULL;
  RAISE NOTICE 'Filtre des conditionnements ajouté';
END $$;

COMMIT;

SELECT name, position('action-lvme-achat-ligne-conditionnement-domain' IN xml) > 0 AS filtre,
       position('$tousConditionnements' IN xml) > 0 AS case_tous
  FROM meta_view WHERE name = 'lvme-commande-achat-line-form' AND module IS NULL;
