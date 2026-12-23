# LVME : écarts entre le cahier de recette et la solution Axelor (23/12/2026)

**Réponse courte : non, la solution en prod ne couvre pas encore tous les besoins du client.**
- Le circuit de **vente** (devis, réservation, commande, BL, facture) fonctionne.
- Le circuit d'**achat** est bloqué au paiement fournisseur.
- Plusieurs besoins du cahier ne sont pas développés : contrats clients, commissions, Factor, proforma complète, déclaration douane, frais de transport au kg…

**Comment ce bilan a été fait :**
- **Source** : les 57 scénarios de l'onglet « Recettes_LVME » du cahier de recette (référence : Document Suivi Projet LVME 16052025), plus les remarques d'Isabelle (onglet « IA Remarques Tests »).
- **Méthode** : comparaison avec les écrans, menus et champs présents dans LVME, plus les tests faits pendant la recette.
- **Limite** : ce n'est pas un test complet de chaque scénario. Les lignes marquées « à vérifier » doivent être testées avant d'être déclarées conformes.

**Légende**
- ✅ **Couvert** : en place (en prod, ou prêt à déployer quand c'est précisé).
- 🟠 **Partiel** : une partie existe, il manque des éléments (listés).
- ❌ **Manquant** : pas développé.
- ⏳ **En attente du client** : bloqué par une information ou une décision de LVME.

## Synthèse

| Statut | Nombre de scénarios |
|---|---|
| ✅ Couvert | 6 |
| 🟠 Partiel | 38 (dont 1 en attente du client) |
| ❌ Manquant | 10 (dont 3 en attente du client) |
| ⏳ En attente du client | 1 |
| Abandonné / hors périmètre | 2 |

**Les manques les plus importants (priorité Haute) :**
1. **Paiement fournisseur** : conditions de paiement, RIB et validation avant paiement (REC-019, REC-029, REC-T01).
2. **Contrats clients** : période, prix, volume, solde (REC-025, REC-043).
3. **Commissions** : rapport mensuel, avances (REC-022, REC-T05).
4. **Affacturage Factor** : sélection, export, suivi (REC-045).
5. **Frais de transport** : 0,42 €/kg, destination, ventilation, Corse (REC-037).
6. **Création des tiers** : KBIS et RIB obligatoires, seule Valérie crée (REC-017).
7. **Retours clients** : lot soldé, n° et bon de retour, avoir (REC-005, REC-T03).
8. **Remises** : escompte automatique, remise globale client, frais de facturation (REC-023, REC-036).

---

## Détail par scénario

### Achat

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-001 | Réception d'arrivage avec n° de lot | 🟠 | Lot créé à la réception, frigo, DLUO, origine, conditionnement, stock mis à jour | Le nombre de colis reçus n'est pas toujours mis à jour (100 au lieu de 98 en test). À corriger |
| REC-001b | Ergonomie de saisie des arrivages | 🟠 | Champs vides par défaut, « Code produit », statuts à embarquer / flottant / en stock, Bateau / Camion, poignée en début de ligne | Totaux du détail (cartons, HT, poids) : capture GESCOM attendue. Présentation « produits mis en avant » : capture Trello attendue |
| REC-005 | Retours avec lot soldé et traçabilité | 🟠 | Retours clients et fournisseurs natifs d'Axelor, avoirs | Rappel d'un lot soldé, n° de retour unique, bon de retour PDF lié à la commande : à développer, puis tester |
| REC-006 | Fiche produit : champs obligatoires et listes | ⏳ | Nom scientifique, origine, conditionnement, unités, DLUO | Mise en conformité suspendue en attendant les captures GESCOM du client |
| REC-007 | Coût de revient net à l'écran et à l'impression | 🟠 | PR net sur la ligne de vente (PR + congélation + RFA + commission), PR du lot calculé à la réception (à déployer) | PR net sur la fiche produit et sur les impressions devis / commande / facture : à vérifier ou ajouter |
| REC-008 | Descriptif, additifs, n° d'agrément | ✅ | Champs « Composition / Additifs » et « N° d'agrément fabricant / usine » sur l'article | |
| REC-029 | Factures et paiements fournisseurs | 🟠 ⏳ | Facture depuis l'arrivage, compte 607000, TVA, taux saisi sur l'arrivage, état des arrivages | **Ventilation bloquée** (aucune condition de paiement fournisseur). Validation obligatoire par Isabelle avant paiement. Archivage électronique du dossier d'arrivage |

### Stock

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-002 | Carton incomplet (prélèvement analyse) | 🟠 | Opérations diverses sur les stocks / lots (sortie de stock) | Statut « Analyse » visible à l'écran et à l'impression, distinction « réservé » / « sorti pour analyse », historique de l'analyse |
| REC-003 | Rotation des stocks | ✅ | Rotation des stocks, Âge des lots, 4 indicateurs | |
| REC-047 | Contrôle des réceptions frigo | 🟠 | Synthèse des arrivages, recherche par n° d'arrivage et date, âge des lots | Pointage frigo avec écarts vs commande, état des réceptions du mois par frigo (contrôle de la facture du prestataire) |
| REC-048 | Types de stocks multiples | 🟠 | Flottant distinct du physique, stock par frigo, réservé | Stock « non commercial » (bureau, analyses) exclu de la vente, stock en reconditionnement (à préciser avec LVME) |

### ADV (administration des ventes)

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-009 | Commandes de réservation | 🟠 | Réservation, conversion en commande ferme, stock réservé distinct, historique des réservations | Droits : seul le commercial référent modifie la réservation d'un client sous contrat, validation du gestionnaire sinon. Journal des transformations et suppressions |
| REC-010 | Chronologie de facturation, clôture mensuelle | 🟠 | Numérotation mensuelle FC / SO + AAMM, périodes, droits de clôture | Remontée des inventaires. Clôture mensuelle complète à tester (REC-T04) |
| REC-011 | Facturation et envoi par email | 🟠 | Impression de vérification, envoi automatique par email après validation | Le compte email d'envoi n'est pas créé en prod |
| REC-011b | Envoi avec circuit de validation | 🟠 | Validation des factures réservée à la comptabilité (PROD_139, à déployer) | Trace de l'envoi (date, destinataire) à vérifier |
| REC-012 | Ergonomie de consultation | 🟠 | Listes dossiers, filtres client / fournisseur / commercial / période, rotation, palmarès, rapport d'incohérences | Vue transporteur (BL + produits + points de livraison), valorisation du stock par fournisseur : à vérifier |
| REC-012b | Rapport d'incohérences | ✅ | Ventes > Rapport d'incohérences | |

### Comptabilité

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-017 | Création et validation des tiers | 🟠 | Nouveau client bloqué « Fiche client à valider » jusqu'à validation par la compta (PROD_139, à déployer) | Seule Valérie peut créer un tiers. KBIS et RIB obligatoires. Champs obligatoires bloquants. Export de suivi des créations. Même circuit pour les fournisseurs |
| REC-018 | Risque client, encours | 🟠 | Encours autorisé, blocage automatique, déblocage réservé à la compta (PROD_139) | Assurance Groupama (avec taux). Rapport des clients à risque. Historique des révisions d'encours. Seule Valérie / la Direction modifient l'encours |
| REC-019 | Termes de paiement, balance, rapprochement fournisseurs | ❌ ⏳ | Balance et rapprochement natifs d'Axelor | Conditions de paiement par défaut sur les fournisseurs (données absentes de GESCOM, réponse de LVME attendue). Paiement USD → EUR à tester |
| REC-020 | TVA, CA par pays, déclaration douane | 🟠 | Rapports de CA natifs, TVA par position fiscale | Rapport « Déclaration douanes annuelle » |
| REC-021 | RFA et groupements | 🟠 | Groupements, règles RFA par produit, liste des RFA par produit / facture | Périodicité configurable (3 / 12 mois) et calcul sur le CA réalisé : à vérifier |
| REC-024 | TVA automatique (produit × pays) | 🟠 | 5,5 % / 20 %, positions France / Corse / CEE / Export, mentions d'exonération | Saisie manuelle du taux interdite sauf Valérie / Admin (aujourd'hui tout le monde peut la modifier) |
| REC-025 | Contrats clients | ❌ | Case « client sous contrat », prix négociés, gamme client | Écran de contrat : période, produits, prix, volume, réservations, prix appliqués automatiquement aux commandes |
| REC-026 | Référence de commande client | 🟠 | Champ référence client natif sur la commande | Obligatoire à la création, affiché sur BL et factures, recherche nom + référence : à vérifier |
| REC-027 | Réservations avancées | 🟠 | Conversion en commande ferme, historique, comptes de réservation | Droits par commercial, filtre DLUO / groupe, champ « réservation issue de / groupe », code couleur DLUO dépassée |
| REC-029 | Factures fournisseurs | voir Achat | | |
| REC-031 | Références douanières produits | ✅ | Code douanier sur l'article, nomenclature douanière | |
| REC-032 | Fichier comptable (FEC) | 🟠 | Exports comptables natifs d'Axelor | Export FEC à tester sur un mois réel (paramétrage des journaux et comptes à valider) |
| REC-045 | Affacturage Factor France | ❌ ⏳ | Gestion native de l'affacturage dans Axelor 8.4.1 (non paramétrée) | Paramétrage, sélection des factures, fichier au format Factor, suivi des factures cédées. Spécifications techniques demandées à LVME |
| REC-046 | Reprise des données | 🟠 | Reprise complète faite (scripts MIG_01 à MIG_16) : articles, tiers, stock par lot, commandes, factures, historique | Reprise finale sur l'extraction de bascule. Conditions de paiement et RIB fournisseurs absents de GESCOM. Contrôle par totaux ancien / nouveau système |
| REC-049 | Fiche client : paiement, relevé, soldes, inactifs | 🟠 | Archivage des clients (remplace « ** »), modes de paiement natifs | Relevé de compte envoyable au client, solde N-1 sur la fiche : à vérifier ou ajouter |

### Commercial

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-023 | Remises et RFA | 🟠 | Remises sur ligne, RFA, frais de congélation | Escompte automatique selon le mode de paiement. Frais de facturation automatiques. Rapport de synthèse des remises |
| REC-033 | Clonage et recherche des commandes | 🟠 | Duplication de commande et de ligne, historique produit, prix négociés | Dernier prix pratiqué pour ce client affiché sur la ligne : à vérifier |
| REC-034 | Comptes commerciaux, délégation | ❌ | Champs « créé par / modifié par » natifs | Comptes nominatifs des commerciaux (aujourd'hui désactivés), délégation temporaire, journal d'audit |
| REC-036 | Prix, remises, commissions | 🟠 | Prix négociés, historique, taux de commission | Remise globale client (ex. 9 %), affichage « prix + remise » ou « prix net », journal des modifications de prix, promotions sans écraser les remises |
| REC-036b | Affichage du prix, traçabilité | 🟠 | Historique produit | Comme REC-036 |
| REC-037 | Frais de transport | 🟠 | Article PORT à 20 %, port payé | Tarif standard 0,42 €/kg, destination obligatoire, ventilation sur les produits (supermarchés), transporteurs et surcoût Corse, marge recalculée |
| REC-038 | Saisie des articles (stock, variantes, équivalents) | ✅ | Recherche par code, Sélect Arrivage (lots vendables, nature Réel / Flottant), Remplacer par équivalent | |
| REC-039 | Réservations avancées | 🟠 | Réservation, conversion, comptes de réservation | Prix mis à jour à la conversion, fournisseur + marque sur chaque ligne réservée, réservations d'un groupe visibles par ses entités |
| REC-040 | Confirmation des commandes | 🟠 | Statut automatique, choix des lots, livraison partielle avec reliquat | Bons frigo et bons transporteur, envoi email depuis l'impression, adresses siège / livrée / facturée, cas Codico, archivage des bons |
| REC-040b | Envoi et archivage, cas Codico | ❌ | | Envoi email des bons, archivage PDF, entité livrée ≠ facturée, validation au siège |
| REC-041 | Facture proforma | 🟠 | Impression proforma native d'Axelor | Mention « Ne vaut pas facture », date d'envoi et statut « en attente de paiement », transformation en facture : à vérifier ou ajouter |
| REC-044 | Ergonomie commerciale | 🟠 | Palmarès client / produit, historique, notes, référence client | Raccourcis clavier, « Ajouter à la commande » depuis le palmarès, proposition du lot à DLUO la plus proche avec alerte prix contrat |
| REC-044b | Confort de saisie | 🟠 | | Comme REC-044 |

### Reporting et direction

| ID | Besoin | Statut | Ce qui existe | Ce qui manque |
|---|---|---|---|---|
| REC-022 | Commissions | 🟠 | Taux de commission sur client / commande / ligne, palmarès par commercial | Rapport « Commissions mensuelles » exportable, calcul sur le CA facturé, avances compensées |
| REC-028 | Rapports de CA, RFA, achats | 🟠 | Rapports de CA natifs, palmarès, liste RFA | Rapport consolidé client / pays / commercial, rapport RFA (avoir ou facture), état achats fournisseurs : à vérifier |
| REC-043 | Statistiques (contrats, prix, livraisons, relances) | ❌ | Historique des prix client-produit | Suivi des contrats (prévu / livré / solde), export GENCODE au format CADART, clients inactifs, relances email |
| REC-043b | Relance des clients inactifs | ❌ | | Vue « clients inactifs depuis X jours », relance |
| REC-050 | Rentabilité, prévisionnel d'achats | 🟠 | Palmarès, marges, rotation, aide au réapprovisionnement | Rentabilité par fournisseur / type de produit, prévisionnel (priorité basse, périmètre à confirmer) |
| REC-051 | Ventes ratées | — | | Abandonné dans le cahier |
| REC-052 | Sujets hors périmètre | — | | À acter avec le client : rapprochement bancaire, portail Codico, OCR |

### Scénarios transverses (bout en bout)

| ID | Scénario | Statut | Commentaire |
|---|---|---|---|
| REC-T01 | De l'achat au paiement fournisseur (USD / EUR) | ❌ ⏳ | Bloqué à la ventilation de la facture fournisseur (conditions de paiement) |
| REC-T02 | De la réservation à l'encaissement client | 🟠 | Testé jusqu'à la facture ventilée et imprimée (FC26120001). Encaissement, commission et RFA non testés |
| REC-T03 | Retour client, avoir et impacts | ❌ | Non testé, dépend de REC-005 |
| REC-T04 | Clôture mensuelle | 🟠 | Droits de clôture en place, export du mois non testé |
| REC-T05 | Fin de période : RFA et commissions | ❌ | Dépend de REC-022 (commissions) |
| REC-T06 | Dépassement d'encours | ✅ | Blocage et déblocage par la compta (PROD_139, à déployer) |

---

## Autres points ouverts (remarques d'Isabelle et projet)

| Sujet | Statut | Commentaire |
|---|---|---|
| Facturation électronique (réforme 2026) | ❌ | Non disponible en Axelor 8.4.1 (à partir de 8.5, et Factor dans la facturation électronique à partir de 9.0). Décision de montée de version ou de plateforme agréée tierce à prendre |
| SSO Microsoft + MFA (remarque 15) | ⏳ | Paramétrage possible. Il faut que l'informatique de LVME ouvre l'accès des PC à lvme-erp.com et crée une application Microsoft Entra ID |
| Plan de retour arrière (remarque 11) | ❌ | Document projet à rédiger avec LVME |
| Lenteur (remarque 7) | 🟠 | PostgreSQL réglé. Certaines actions prennent encore 20 à 40 secondes. Analyse du journal des requêtes lentes à faire |
| Articles en « Sac » (36 articles) | ❌ | La confirmation de commande bloque (conversion Sac → KG) |
| Pièces jointes en prod | ❌ | Stockées dans le dossier temporaire de Tomcat : risque de perte au redémarrage. À déplacer |
| RIB de la société | ⏳ | Vide : nécessaire sur les factures et pour les virements |
| Prix de revient GESCOM en dollars | ⏳ | Sur certains arrivages, PR plus bas que le prix d'achat : à faire expliquer par LVME |
| Questions de migration (remarques 17 à 20) | 🟠 | Réponses fournies : historique complet repris, table des contrats vide dans GESCOM |

## Prêt mais pas encore en prod
- **PROD_139** : rôle Comptabilité (encours, validation des factures, fiches clients à valider).
- **War + PROD_140** : prix de revient des lots calculé à la réception.
