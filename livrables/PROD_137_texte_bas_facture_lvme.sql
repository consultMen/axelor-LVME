-- PROD_137 : texte en bas des factures — « … d'avoir choisi Axelor » remplacé par « … d'avoir choisi LVME »
-- Le texte vient de la configuration comptable de la société (Configuration comptable > Facturation >
-- « Encart client facture », champ account_account_config.invoice_client_box), resté à la valeur de démo.
-- Ne touche que ce mot dans ce champ. Relançable.
BEGIN;

UPDATE account_account_config
   SET invoice_client_box = replace(invoice_client_box, 'choisi Axelor', 'choisi LVME'),
       version = version + 1
 WHERE invoice_client_box LIKE '%choisi Axelor%';

COMMIT;

-- Contrôle attendu : le texte se termine par « d'avoir choisi LVME. » et plus aucune ligne avec Axelor
SELECT id, invoice_client_box,
       (SELECT count(*) FROM account_account_config WHERE invoice_client_box ILIKE '%axelor%') AS reste_axelor
  FROM account_account_config;
