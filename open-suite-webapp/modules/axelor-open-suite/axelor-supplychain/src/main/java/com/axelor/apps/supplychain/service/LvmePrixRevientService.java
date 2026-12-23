package com.axelor.apps.supplychain.service;

import com.axelor.apps.base.db.Company;
import com.axelor.apps.base.db.Currency;
import com.axelor.apps.purchase.db.PurchaseOrder;
import com.axelor.apps.purchase.db.PurchaseOrderLine;
import com.axelor.apps.stock.db.StockMove;
import com.axelor.apps.stock.db.StockMoveLine;
import com.axelor.apps.stock.db.TrackingNumber;
import com.axelor.apps.stock.db.repo.StockMoveRepository;
import java.math.BigDecimal;
import java.math.RoundingMode;

/**
 * LVME : prix de revient d'un lot reçu (« Saisie Réel » d'un arrivage), comme GESCOM.
 *
 * <p>PR/kg = prix d'achat converti en € par unité de stock + frais d'approche au kg.
 *
 * <ul>
 *   <li>Conversion : prix en devise ÷ « Cours » saisi sur l'arrivage (devise pour 1 €, convention
 *       GESCOM) ; sans cours saisi, contre-valeur calculée par Axelor au taux officiel.
 *   <li>Le PR réel du lot à la réception est ce PR/kg : les frais de congélation ne s'appliquent
 *       qu'après 3 mois (ligne de vente, cession des frais de stockage).
 *   <li>Ne remplace jamais un PR réel déjà renseigné (repris de GESCOM ou corrigé) ; le « Prix de
 *       revient U.V » saisi sur la commande d'achat est, lui, recalculé.
 * </ul>
 */
public class LvmePrixRevientService {

  protected static final int SCALE = 10;

  public void calculerDepuisArrivage(StockMove arrivage) {
    if (arrivage == null
        || arrivage.getTypeSelect() != StockMoveRepository.TYPE_INCOMING
        || Boolean.TRUE.equals(arrivage.getIsReversion())
        || arrivage.getStockMoveLineList() == null) {
      return;
    }
    Company societe = arrivage.getCompany();
    Currency deviseSociete = societe != null ? societe.getCurrency() : null;
    BigDecimal cours = arrivage.getLvmeCours();

    for (StockMoveLine ligne : arrivage.getStockMoveLineList()) {
      // PR réel déjà renseigné (repris de GESCOM ou corrigé à la main) : on n'y touche pas.
      // Le « Prix de revient U.V » saisi sur la commande d'achat ne compte pas : il est recalculé.
      if (positif(ligne.getPrixRevientReel())) {
        continue;
      }
      BigDecimal prixAchatEuro = prixAchatEuro(ligne, deviseSociete, cours);
      if (!positif(prixAchatEuro)) {
        continue;
      }
      PurchaseOrderLine achat = ligne.getPurchaseOrderLine();
      BigDecimal frais =
          positif(ligne.getFraisApprocheKg())
              ? ligne.getFraisApprocheKg()
              : achat != null && positif(achat.getFraisApprocheKg())
                  ? achat.getFraisApprocheKg()
                  : BigDecimal.ZERO;
      BigDecimal prKg = prixAchatEuro.add(frais).setScale(SCALE, RoundingMode.HALF_UP);

      ligne.setPrKg(prKg);
      ligne.setPrixRevientReel(prKg);
      BigDecimal qte = ligne.getRealQty() != null ? ligne.getRealQty() : ligne.getQty();
      if (qte != null) {
        ligne.setMontantReel(qte.multiply(prKg).setScale(4, RoundingMode.HALF_UP));
      }

      TrackingNumber lot = ligne.getTrackingNumber();
      if (lot != null && !positif(lot.getPrixRevientReel())) {
        lot.setPrixRevientReel(prKg);
      }

      if (achat != null && !positif(achat.getPrixRevientReel())) {
        achat.setPrKg(prKg);
        achat.setPrixRevientReel(prKg);
        if (achat.getQty() != null) {
          achat.setMontantReel(achat.getQty().multiply(prKg).setScale(4, RoundingMode.HALF_UP));
        }
      }
    }
  }

  /** Prix d'achat en € par unité de stock de la ligne (remises comprises). */
  protected BigDecimal prixAchatEuro(StockMoveLine ligne, Currency deviseSociete, BigDecimal cours) {
    PurchaseOrderLine achat = ligne.getPurchaseOrderLine();
    if (achat == null) {
      // arrivage sans commande d'achat : prix de la ligne, en devise de la société
      return positif(ligne.getCompanyUnitPriceUntaxed())
          ? ligne.getCompanyUnitPriceUntaxed()
          : ligne.getUnitPriceUntaxed();
    }
    if (!positif(achat.getQty()) || !positif(achat.getExTaxTotal())) {
      return null;
    }
    BigDecimal prixDevise = achat.getExTaxTotal().divide(achat.getQty(), SCALE, RoundingMode.HALF_UP);
    PurchaseOrder commande = achat.getPurchaseOrder();
    Currency devise = commande != null ? commande.getCurrency() : null;
    if (devise == null || deviseSociete == null || devise.equals(deviseSociete)) {
      return prixDevise;
    }
    if (positif(cours)) {
      return prixDevise.divide(cours, SCALE, RoundingMode.HALF_UP);
    }
    // pas de cours saisi : contre-valeur d'Axelor (taux officiel)
    return positif(achat.getCompanyExTaxTotal())
        ? achat.getCompanyExTaxTotal().divide(achat.getQty(), SCALE, RoundingMode.HALF_UP)
        : null;
  }

  protected boolean positif(BigDecimal valeur) {
    return valeur != null && valeur.signum() > 0;
  }
}
