# Scénarios de recette LVME – circuit Achat et circuit Vente, de bout en bout

Basés sur le cahier de recette (REC-T01 « De l'achat au paiement fournisseur » et REC-T02 « De la réservation
à l'encaissement client », avec les REC qu'ils traversent). À dérouler **en local** (http://localhost:8080/axelor-erp)
avant le déploiement, puis à refaire en prod après le déploiement.

Pour chaque étape : faire l'action, comparer au **Attendu**, noter ✅ / ❌ + n° du document et capture en cas d'écart.
Les étapes marquées ⛔ ne sont pas encore développées : on les montre comme « point ouvert », pas comme anomalie.

---

## Scénario 1 – Achat : de la commande fournisseur au paiement (REC-T01)

**Données de test** : fournisseur **HAI HA CO LTD VIETNAM** (devise USD), article **SEIMCRSP206** – Blanc de seiche
Matsukasa 20/40. Notez avant de commencer le stock de l'article (Stocks > État des stocks par lots, filtre produit).

### 1.1 Commande fournisseur en USD (REC-001, Évolutions B)
Menu **Achats > Commandes fournisseurs**, bouton **Nouveau**.
1. Fournisseur : HAI HA. Vérifier que la devise passe en **USD**.
2. Renseigner **Cours**, **Couvert** (ex. 1,08 / 1,07). Enregistrer.
3. Ligne : article SEIMCRSP206, **Nb colis 100**, prix d'achat en USD, Ok, enregistrer.
   - **Attendu** : montants en USD, équivalent € au taux officiel Axelor ; nombres à **2 décimales** ;
     champ **Incoterm** présent (achats uniquement) : choisir **CFR**.
4. Bouton **A embarquer** puis **Flottant**.
   - **Attendu** : un **arrivage** est créé, case **À embarquer** cochée, lots **AE…** ; puis lots **FL…** au passage
     en Flottant. Cours / Couvert recopiés sur l'arrivage.

### 1.2 Arrivage flottant vendable (REC-048, REC-038)
Menu **Stocks > Arrivages**, filtre Nature « Arrivage Flottant ».
1. Ouvrir l'arrivage, bouton **Editer**.
   - **Attendu** : PDF de l'arrivage (lignes, lots, colis, poids, Somme).
2. Dans **Stocks > État des stocks par lots**, chercher l'article.
   - **Attendu** : le lot FL… apparaît en **Flottant**, colis disponibles = 100 (vendable avant arrivée).

### 1.3 Réception au frigo avec lots (REC-001, REC-047)
1. Sur l'arrivage : choisir le **frigo** (bouton **Frigo → toutes les lignes**), saisir les quantités réellement
   reçues (ex. 98 colis sur 100), DLUO, origine.
2. Bouton **Saisie Réel**.
   - **Attendu** : arrivage en **Réel**, lot attribué à chaque ligne, stock physique du frigo augmenté de 98 colis ;
     l'écart 98 / 100 apparaît dans **Ventes > Rapport d'incohérences** (type « commandé ≠ reçu »).
3. Commande fournisseur : bouton **En Stock** si elle n'y est pas passée seule.

### 1.4 Facture fournisseur (REC-029)
1. Depuis l'arrivage réalisé, bouton **Factures** (ou la commande fournisseur), générer la facture fournisseur.
   - **Attendu** : facture brouillon en **USD**, lignes et quantités reçues reprises **sans ressaisie**,
     TVA d'import / CEE selon la position fiscale du fournisseur.
2. **Valider** puis **Ventiler**.
   - **Attendu** : n° définitif, écriture comptable créée (fournisseur au crédit, achats au débit, en €).

### 1.5 Paiement fournisseur (REC-019)
Menu **Facturation > Factures fournisseurs**, ouvrir la facture.
1. Bouton **Enregistrer un paiement** : montant en USD, date, mode virement.
   - **Attendu** : facture soldée ; écriture de règlement ; écart de change éventuel comptabilisé.
   - ⛔ Rapprochement bancaire multi-devise : hors périmètre (REC-052).

---

## Scénario 2 – Vente : de la réservation à l'encaissement (REC-T02)

**Données de test** : compte de réservation **RELAIS D'OR - RESERVATION**, client livré **RELAIS D'OR PROVENCE**
(LJM13, RFA 8,85 %, commercial Michèle Bartolini) ; article reçu au scénario 1 **ou** CREECBAR083 (lot 4321/260818,
FRIPACK). Notez les colis Stock / Rsv / Dispo du lot.

### 2.1 Réservation (REC-009, REC-027, REC-039)
**Ventes > Devis clients**, **+**.
1. Client : le compte de réservation ; cocher **Réservation**.
2. Ligne : article, **Sélect Arrivage** → choisir le lot, **10 colis**, prix négocié. Ok, Ctrl + S.
   - **Attendu** : quantité = colis × poids du colis (si 0 : conditionnement sans poids, point de données connu),
     TVA **5,5 %**, 2 décimales.
3. **Finaliser**, **Confirmer**.
   - **Attendu** : **pas** de fenêtre « Incoterm » ; BL planifié créé ; sur Sélect Arrivage d'un autre devis, le lot
     affiche **+10 réservés**, dispo −10.
4. **Ventes > Historique des réservations** : cliquer le compte.
   - **Attendu** : la réservation dans « Réservé » (produit, lot, frigo, colis) ; double-clic = fiche « Ligne réservée »,
     fermeture sans blocage ; icône ↗ = ouvre la commande.

### 2.2 Passage en commande ferme et livraison partielle (REC-009, REC-040)
1. Onglet **Réservation** de la commande : **Valider la réservation** (client sans contrat), puis **Convertir en
   commande ferme**, Ok.
   - **Attendu** : badge **Vendu**, « Convertie en ferme le » rempli ; historique de la commande tracé.
2. Ouvrir le BL, **quantité réelle 4 colis**, **Réaliser**, garder le reliquat.
   - **Attendu** : BL réalisé, **BL de reliquat** de 6 colis ; lot : stock −4, **6 réservés**.
   - ⛔ Reprendre une partie d'une réservation depuis une **autre** commande (mixte réservation + stock) : en
     conception avec Isabelle.

### 2.3 Facture client (REC-011, REC-023, REC-024, REC-037)
1. Sur la commande, ajouter une ligne **FRAIS DE TRANSPORT** (taper « FRAIS ») 150 € — avant la confirmation, ou
   via **Modifier la commande** si livré plus tard.
   - **Attendu** : ligne de port à **20 %**, compte 708500.
2. **Générer facture** (sur la part livrée).
   - **Attendu** : facture brouillon avec les lignes livrées + port ; TVA par taux (5,5 % / 20 %) ; une ligne
     négative éventuelle garde sa TVA négative ; client Corse → 2,1 %, CEE → 0 % + mention d'exonération.
3. **Valider**, **Imprimer** (contrôle), **Ventiler**.
   - **Attendu** : n° **FC + année + mois + compteur** ; écriture client / ventes 7071000 / TVA ; e-mail de facture
     envoyé (REC-011, mettre votre adresse sur la fiche client pendant le test).
4. **Ventes > Listes Dossiers** : BL facturés → la facture apparaît avec le BL.

### 2.4 Commission, RFA, encours (REC-018, REC-021, REC-022)
1. **Palmarès par commercial** sur la période : le CA de la facture est rattaché à Michèle Bartolini.
2. Écran RFA : la facture apparaît avec le taux 8,85 %.
3. Fiche client : encours augmenté du TTC.

### 2.5 Encaissement ou cession à Factor (REC-045)
1. Facture : **Enregistrer un paiement** (virement).
   - **Attendu** : facture soldée, encours diminué.
2. ⛔ Cession à Factor France (quittance subrogatoire, fichier) : paramétrage en attente des spécifications Factor
   demandées à LVME.

---

## Points connus à annoncer avant le test (pas des anomalies)
- Conditionnements repris de GESCOM **sans poids** (623 / 626) : la quantité reste à 0, la saisir à la main.
- 39 articles ont du stock en **Sac** et en **KG** : erreur « conversion Sac → KG » à la confirmation. Tester avec
  un article en KG partout (ex. CREECBAR083).
- Remarque 4 (annuler une commande / remplacer par un équivalent) : développée, **pas livrée** (PROD_127).
- Réservation consommée partiellement depuis une autre commande : en conception (réunion du 23/12).

## Tableau de suivi
| Étape | Résultat | N° document / remarque |
|---|---|---|
| 1.1 Commande fournisseur USD | | |
| 1.2 Arrivage flottant | | |
| 1.3 Réception frigo + lots | | |
| 1.4 Facture fournisseur | | |
| 1.5 Paiement fournisseur | | |
| 2.1 Réservation | | |
| 2.2 Commande ferme + livraison partielle | | |
| 2.3 Facture client | | |
| 2.4 Commission / RFA / encours | | |
| 2.5 Encaissement | | |
