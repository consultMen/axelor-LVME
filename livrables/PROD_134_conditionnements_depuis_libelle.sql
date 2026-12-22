-- PROD_134 : conditionnements — remplit Unités/colis, Poids/colis et Coefficient poids net à partir du libellé
-- (recette, remarque 20 : les poids / montants des lignes d'achat restaient à 0).
-- La reprise GESCOM n'a apporté que le code et le libellé des conditionnements.
--   Unités/colis : nombre avant le « X »          ex. (6X2) 12KG BT -> 6 ; 10 PCS X300G -> 10
--   Poids/colis  : total en KG du libellé          ex. (6X2) 12KG BT -> 12
--                  sinon unités x grammes / 1000   ex. 12X400G -sac  -> 4,8
--   Coef. net    : 1 (net = brut) quand il est vide ou à 0
-- Ne remplit QUE les valeurs vides ou à 0 : rien de déjà saisi n'est écrasé. Relançable.
-- Le poids du catalogue fournisseur reste prioritaire sur la ligne d'achat (code Java).
BEGIN;

CREATE TEMP TABLE lvme_cond_lu ON COMMIT DROP AS
SELECT id,
  (regexp_match(upper(label), '^\s*\(?\s*([0-9]+)\s*(?:PCS\s*)?X'))[1]::numeric AS nb,
  coalesce(
    replace(coalesce(
      (regexp_match(upper(label), '\)\s*([0-9]+(?:[.,][0-9]+)?)\s*KG'))[1],
      (regexp_match(upper(label), '([0-9]+(?:[.,][0-9]+)?)\s*KG(?!.*KG)'))[1]), ',', '.')::numeric,
    (regexp_match(upper(label), '^\s*\(?\s*([0-9]+)\s*(?:PCS\s*)?X'))[1]::numeric
      * replace((regexp_match(upper(label),
          '^\s*\(?\s*[0-9]+\s*(?:PCS\s*)?X\s*([0-9]+(?:[.,][0-9]+)?)\s*G'))[1], ',', '.')::numeric / 1000
  ) AS kg
FROM purchase_conditionnement;

UPDATE purchase_conditionnement c SET unites_par_colis = l.nb, updated_on = now()
FROM lvme_cond_lu l
WHERE l.id = c.id AND l.nb > 0 AND coalesce(c.unites_par_colis, 0) = 0;

UPDATE purchase_conditionnement c SET poids_par_colis = round(l.kg, 3), updated_on = now()
FROM lvme_cond_lu l
WHERE l.id = c.id AND l.kg > 0 AND coalesce(c.poids_par_colis, 0) = 0;

UPDATE purchase_conditionnement SET coef_poids_net = 1, updated_on = now()
WHERE coalesce(coef_poids_net, 0) = 0;

COMMIT;

SELECT count(*) AS conditionnements,
       count(*) FILTER (WHERE unites_par_colis > 0) AS avec_unites,
       count(*) FILTER (WHERE poids_par_colis > 0)  AS avec_poids,
       count(*) FILTER (WHERE coef_poids_net > 0)   AS avec_coef
FROM purchase_conditionnement;
