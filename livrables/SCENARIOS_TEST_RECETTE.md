# LVME : scénarios de test de la recette (24/12/2026)

Ce document sert à tester soi-même :
- **Partie 1** : chaque remarque d'Isabelle déjà corrigée, avec un exemple précis ;
- **Partie 2** : le circuit d'achat complet ;
- **Partie 3** : le circuit de vente complet.

Où tester : **en prod** (https://lvme-erp.com) pour ce qui est marqué « En prod », **en local** (http://localhost:8080/axelor-erp) pour ce qui est marqué « À déployer ».

## Données conseillées pour les tests

| Quoi | Exemple | Remarque |
|---|---|---|
| Client France | **ALPAGEL GAP** | |
| Client CEE (Belgique) | **WANG LI SPRL** | Facture à 0 % de TVA |
| Fournisseur | **CABOMAR** | A les crevettes CREECBAR083 au catalogue (12 kg/colis) |
| Article vente | **THONLONGE99** (longe de thon), lot **2775/260658** au frigo FRIPACK | Tout en KG |
| Article vente (autre) | **CREECRBT107** (crevette entière crue) | A des lots réels et flottants |
| Article achat | **CREECBAR083** (crevette), conditionnement **(6X2) 12KG BT** | |

À **éviter** pendant la démo :
- **WAKAME** et les articles dont le stock est en « Sac » : la confirmation bloque (« conversion Sac → KG ») ;
- le lot **2393** de THONLONGE99 : D.D.M. au 30/12/2022, périmé.

À savoir : certaines actions (enregistrer, finaliser, confirmer) prennent **20 à 40 secondes** en prod. « Merci de patienter » est normal pour l'instant.

---

# Partie 1 : tester chaque remarque corrigée

## Remarques 1, 2 et 2b : écrans et filtres en français (En prod)
1. Ouvre **Ventes > Devis clients**.
2. Clique sur la petite flèche à côté de la recherche (les filtres).
3. ✅ Attendu : les filtres sont en français (« Devis de mon équipe », « Ventes de mon équipe »). Aucun menu en anglais.

## Remarque 3 : affichage à 2 décimales (En prod)
1. Ouvre un devis existant, puis une ligne.
2. ✅ Attendu : « 1,00 kg », « 4,15 € », « 0,00 colis ». Plus de 0,000 ou 0,0000.

## Remarque 4 : annuler, modifier, remplacer par un équivalent (En prod)
Sur un devis de test confirmé (client ALPAGEL GAP, THONLONGE99) :
1. **Remplacer par équivalent** : sur la ligne, clique sur « Remplacer par équivalent ».
   ✅ Une liste de lots équivalents s'affiche. Après le choix, la ligne change d'article et **garde le prix négocié**, avec une trace du remplacement.
2. **Modifier la commande** : clique sur « Modifier la commande », puis sur le **crayon en haut de la fiche**, puis sur celui de la ligne. Passe de 4 à 3 colis, puis clique sur « Valider les changements ».
   ✅ Le montant et le BL sont recalculés avec 3 colis.
3. **Annuler la commande** : clique sur « Annuler », choisis le motif « Rupture de stock / produit indisponible ».
   ✅ La commande passe en **Annulée**, son BL est annulé, et les colis réservés sont **libérés** : dans « Sélect Arrivage », le lot retrouve ses colis disponibles.

## Remarque 7 : lenteur de la VM (En prod, à confirmer)
- Rien à cliquer : PostgreSQL a été réglé (mémoire de 128 Mo à 4 Go).
- ✅ Attendu : listes et recherches plus rapides. Noter les écrans encore lents (plus de 2 secondes) pour les corriger.

## Remarque 18 : fournisseurs filtrés à la génération d'une commande d'achat (En prod)
1. Ouvre une commande client confirmée avec la crevette **CREECBAR083**.
2. Sélectionne la ligne et clique sur **« Générer cmde fournisseur »**.
3. Ouvre la loupe du champ fournisseur.
4. ✅ Attendu : la fenêtre s'intitule « Fournisseurs » et propose **une quinzaine de fournisseurs de crevettes** (LOLIGO, SOMEGEL, CABOMAR…), pas ADOBE ni les banques.
5. Ferme sans générer si c'est seulement un test.

## Remarque 20 : ligne d'achat (conditionnement, poids, montant, TVA) (En prod)
1. **Achats > Commandes d'achat > Nouvelle**, fournisseur **CABOMAR**.
2. Ajoute une ligne : article **CREECBAR083**.
3. Ouvre le champ **Condit.**
   ✅ Seulement **4 conditionnements** (ceux de l'article). Coche la case **« Tous »** : ✅ les 626 apparaissent.
4. Choisis **(6X2) 12KG BT**, saisis **10 colis** et un prix de **8,20**.
5. ✅ Attendu :
   - Poids/colis : **12,00** ;
   - Poids total : **120,00 kg** ;
   - Montant HT : **984,00 €** ;
   - TVA : **5,5 %**.

## Remarque 21 : TVA 5,5 % et mention d'exonération (En prod)
1. Crée une facture client brouillon pour **WANG LI SPRL** (Belgique), avec une ligne de crevettes.
2. ✅ Attendu : position fiscale **Intra UE**, TVA **0 %**.
3. Imprime la facture.
4. ✅ Attendu : en bas du PDF, « Exonération de TVA, article 262 ter I du CGI ».
5. Pour un client France (ALPAGEL GAP) : ✅ TVA **5,5 %** sur les produits de la mer, 20 % sur le port.

## Remarque 22 : Sélect Arrivage (variantes, réel / flottant) (En prod)
1. Nouveau devis pour **ALPAGEL GAP**, ligne **THONLONGE99**, puis **« Sélect Arrivage »**.
2. ✅ Attendu : **5 lots** au lieu de 132, seulement ceux avec du stock.
3. ✅ Colonnes Origine, Conditionnement, Frigo, D.D.M. et **Nature** (Réel / Flottant).
4. Avec **CREECRBT107** : ✅ des lots **Flottant** apparaissent en bleu.

## Remarque 23 : facture complète et imprimée (En prod)
Exemple déjà fait : facture **FC26120001** (commande SO26120005).
1. Ouvre la facture, **Rapports**, puis choisis **« Facture originale »** dans « Type de facture », puis **Imprimer**.
2. ✅ Attendu : logo LVME, condition « A 60 JOURS », TVA 5,5 %, et en bas « … d'avoir choisi **LVME** ».

## Remarques 12, 16 et 17 : rôle de la comptabilité (À déployer, PROD_139)
Préparation (compte admin) : **Administration > Utilisateurs**.
- Crée **valerie**, groupe **Comptabilité**, société active LVME.
- Crée **commercial.test**, sans groupe Comptabilité, société active LVME.

**Remarque 17 : encours**
1. En admin, mets un **Encours autorisé** de **100 €** sur le client ALPAGEL GAP (fiche client, onglet Comptabilité).
2. Connecté en **commercial.test** : devis ALPAGEL GAP, 10 colis de THONLONGE99, puis **Finaliser**.
   ✅ Message « encours dépassé », le devis est **Bloqué**, et le bouton **« Déblocage manuel » n'apparaît pas**.
3. Connecté en **valerie** : **Facturation > Commandes bloquées (encours)**.
   ✅ Le devis est dans la liste. Ouvre-le, puis **« Déblocage manuel »** : le badge « Bloqué » disparaît.
4. En **commercial.test** : **Finaliser**, puis **Confirmer**. ✅ Ça passe.
5. Remets l'encours du client à sa valeur d'origine.

**Remarque 16 : validation des factures**
1. En **commercial.test** : ouvre une facture client brouillon et clique sur **Valider**.
   ✅ Refus : « Seule la comptabilité peut valider ou ventiler une facture client. »
2. En **valerie** : **Facturation > Factures clients à valider**, puis **Valider**. ✅ Ça passe.

**Remarque 12 : nouvelles fiches clients**
1. En **commercial.test** : **Ventes > Clients > Nouveau**, crée un client.
2. Fais un devis pour ce client et clique sur **Finaliser**. ✅ Bloqué : « Fiche client à valider ».
3. En **valerie** : **Facturation > Fiches clients à valider**. Ouvre la fiche, onglet **Blocages**, et supprime la ligne « Fiche client à valider ».
   ✅ Le devis du client peut maintenant être finalisé.

## Prix de revient du lot reçu (À déployer, war + PROD_140)
- Voir la Partie 2, étape 6.
- ✅ Attendu : le lot reçu a un prix de revient égal au prix d'achat en € plus les frais d'approche, et non plus 0.

---

# Partie 2 : scénario d'achat complet

**Exemple** : LVME achète 10 colis de crevettes CREECBAR083 à CABOMAR, en dollars.

| Étape | Où / quoi cliquer | Ce qu'il faut saisir | ✅ Résultat attendu |
|---|---|---|---|
| 1. Commande d'achat | **Achats > Commandes d'achat > Nouvelle** | Fournisseur **CABOMAR**, devise **USD** | La fiche s'ouvre |
| 2. Ligne d'achat | Ajouter une ligne | Article **CREECBAR083**, Condit. **(6X2) 12KG BT**, **10 colis**, prix **8,20**, frais d'approche au kg (ex. **0,39**) | 120 kg, montant **984,00**, TVA 5,5 % |
| 3. Valider la commande | Boutons de validation en haut de la commande | — | Un **arrivage « à embarquer »** est créé |
| 4. Bateau parti | Sur l'arrivage : bouton **Flottant** | — | L'arrivage passe en **Flottant**. Le lot est visible en bleu dans « Sélect Arrivage » côté vente |
| 5. Réception | Sur l'arrivage : bouton **Frigo → toutes les lignes**, puis **Saisie Réel** | Frigo (ex. **FRIPACK**), **Cours** du dollar (ex. **1,08**), colis réellement reçus | L'arrivage passe en **Réel**, le stock augmente |
| 6. Prix de revient du lot | Ouvrir la ligne de l'arrivage, ou « Sélect Arrivage » côté vente | — | **PR = 8,20 ÷ 1,08 + 0,39 = 7,98 €/kg** (à déployer, sinon 0) |
| 7. Impression | Sur l'arrivage : **Editer** | — | La fiche arrivage s'imprime |
| 8. Facture fournisseur | Sur l'arrivage : **Factures** | — | Facture fournisseur brouillon, compte **607000**, TVA 5,5 % |
| 9. Valider la facture | **Valider** | — | ✅ |
| 10. Ventiler | **Ventiler** | — | ⚠️ **Bloqué aujourd'hui** : « Condition de paiement absente » (voir ci-dessous) |
| 11. Paiement fournisseur | — | — | ⚠️ Pas encore testable (dépend de l'étape 10) |

**Points bloquants connus du circuit d'achat :**
- **Étape 10** : aucun fournisseur n'a de condition de paiement, de mode de paiement ni de RIB, et GESCOM n'en contient pas. On attend la réponse d'Isabelle (délai par défaut, mode de paiement, RIB des fournisseurs principaux).
- **Étape 5** : le nombre de colis reçus n'est pas toujours mis à jour (100 au lieu de 98 dans notre test).
- **Étape 6** : à vérifier avec LVME. Sur certains arrivages GESCOM en dollars, le prix de revient est plus bas que le prix d'achat (exemple : 260801, achat 12,20 €, PR 6,90 €).

---

# Partie 3 : scénario de vente complet

**Exemple** : ALPAGEL GAP commande 4 colis de longe de thon THONLONGE99.

| Étape | Où / quoi cliquer | Ce qu'il faut saisir | ✅ Résultat attendu |
|---|---|---|---|
| 1. Devis | **Ventes > Devis clients > Nouveau** | Client **ALPAGEL GAP** | La fiche s'ouvre |
| 2. Ligne et lot | Ajouter une ligne, article **THONLONGE99**, puis **Sélect Arrivage** | Lot **2775/260658** (FRIPACK), **4 colis** | Poids et montant calculés (ex. 51 kg × 9,50 = **484,50 € HT**), TVA **5,5 %**, prix de revient et **marge** affichés |
| 3. Port (si besoin) | Ajouter une ligne article **PORT** | Montant du transport | TVA **20 %** sur le port |
| 4. Finaliser | **Finaliser** | — | Pas de fenêtre « Incoterm ». Si le client dépasse son encours : **Bloqué** (voir remarque 17) |
| 5. Confirmer | **Confirmer** | — | Commande **SO…** créée, **colis réservés** sur le lot (dans « Sélect Arrivage », la colonne « Colis Dispo » baisse de 4) |
| 6. Livraison | Ouvrir le **BL** de la commande, puis **Réaliser** | Quantités livrées (on peut livrer moins : un **reliquat** est créé pour le reste) | Le stock du lot baisse |
| 7. Imprimer le BL | **Imprimer** sur le BL | — | PDF du BL avec le logo LVME |
| 8. Facture | Sur la commande : **Générer facture** | — | Facture brouillon, TVA 5,5 % |
| 9. Valider | **Valider** (la compta seulement, après PROD_139) | — | ✅ |
| 10. Ventiler | **Ventiler** | — | Numéro **FC…**, écriture comptable créée |
| 11. Imprimer la facture | **Rapports**, Type **« Facture originale »**, puis **Imprimer** | — | Logo LVME, échéance, TVA 5,5 %, « … d'avoir choisi LVME » |
| 12. Paiement client | Sur la facture : enregistrer le paiement | Montant TTC | Facture **soldée** (à tester) |

**Variante réservation** (même client, même article) :
1. Sur le devis, coche **Réservation**, puis **Finaliser** et **Confirmer**.
   ✅ Les colis sont réservés et visibles dans **Ventes > Historique des réservations**.
2. Pour livrer, clique d'abord sur **« Valider réservation »** pour la passer en commande ferme.
   ✅ Avant cela, le BL est refusé : « La commande … est une réservation : convertissez-la en commande ferme avant de livrer. »

**Variante client CEE** : refaire les étapes 1 à 11 avec **WANG LI SPRL**.
✅ TVA à 0 % et mention d'exonération en bas de la facture.

---

# Ce qui reste à déployer en prod
- **PROD_139** : rôle Comptabilité (remarques 12, 16 et 17), puis redémarrage de Tomcat et création du compte de Valérie.
- **War recompilé + PROD_140** : prix de revient des lots reçus.

# Ce qui reste en attente de LVME
- Conditions de paiement, mode de paiement et RIB des fournisseurs (bloque la ventilation des factures fournisseurs).
- Remarque 11 : plan de retour arrière (document projet à construire ensemble).
- Remarque 15 : SSO Microsoft (accès des PC à lvme-erp.com, application Microsoft Entra ID).
- Prix de revient GESCOM plus bas que le prix d'achat sur certains arrivages en dollars : à expliquer.
