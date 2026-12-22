-- PROD_135 : mention d'exonération de TVA en pied de facture (recette, remarque 21)
-- Axelor imprime en pied de facture la « mention TVA » du client (Partner.specificTaxNote) quand sa position
-- fiscale demande une mention (CEE : art. 262 ter I du CGI ; Export : art. 262 I du CGI). Cette mention est
-- recopiée depuis la position fiscale quand on la choisit à l'écran, mais PROD_125 a posé les positions
-- fiscales en SQL : les clients CEE / Export n'ont donc pas de mention, et leurs factures sortiraient sans.
-- Ce script recopie le texte de la position fiscale sur ces clients (comme le fait l'écran). Relançable.
BEGIN;

UPDATE base_partner p
   SET specific_tax_note = fp.customer_specific_note_text,
       version = p.version + 1,
       updated_on = now()
  FROM account_fiscal_position fp
 WHERE fp.id = p.fiscal_position
   AND fp.customer_specific_note
   AND coalesce(fp.customer_specific_note_text, '') <> ''
   AND coalesce(p.specific_tax_note, '') IS DISTINCT FROM fp.customer_specific_note_text;

COMMIT;

-- Contrôle attendu : pour CEE et IE, avec_mention = clients ; sans_mention = 0
SELECT fp.code,
       count(*) AS clients,
       count(*) FILTER (WHERE p.specific_tax_note = fp.customer_specific_note_text) AS avec_mention,
       count(*) FILTER (WHERE coalesce(p.specific_tax_note, '') = '') AS sans_mention
  FROM base_partner p
  JOIN account_fiscal_position fp ON fp.id = p.fiscal_position
 WHERE fp.customer_specific_note
 GROUP BY fp.code
 ORDER BY fp.code;
