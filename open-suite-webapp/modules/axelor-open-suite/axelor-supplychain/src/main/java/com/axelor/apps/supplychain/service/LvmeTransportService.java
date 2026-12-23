package com.axelor.apps.supplychain.service;

import com.axelor.apps.base.AxelorException;
import com.axelor.apps.base.db.Address;
import com.axelor.apps.base.db.Company;
import com.axelor.apps.base.db.Partner;
import com.axelor.apps.base.db.Product;
import com.axelor.apps.base.db.repo.CompanyRepository;
import com.axelor.apps.sale.db.SaleOrder;
import com.axelor.apps.sale.db.SaleOrderLine;
import com.axelor.apps.sale.service.saleorder.SaleOrderComputeService;
import com.axelor.apps.sale.service.saleorderline.SaleOrderLineComputeService;
import com.axelor.apps.supplychain.db.PrixNegocie;
import com.axelor.db.Query;
import com.axelor.inject.Beans;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;

/**
 * LVME REC-037 : frais de transport des commandes clients.
 *
 * <ul>
 *   <li>Coût port/kg proposé sur la commande : tarif Corse de la société si le client est en
 *       position fiscale Corse ou livré en 20xxx, sinon tarif standard (0,42 €/kg).
 *   <li>Coût port/kg de la ligne : celui du prix négocié client-produit en vigueur s'il existe,
 *       sinon celui de la commande. Il est ajouté au P.R. net, donc déduit de la marge.
 *   <li>« Transport inclus dans les prix » (coché d'office pour les supermarchés) : le coût/kg est
 *       ajouté automatiquement au prix unitaire des lignes, la part ajoutée est gardée dans
 *       « Surcoût transport ».
 * </ul>
 */
public class LvmeTransportService {

  public static final String CODE_ARTICLE_PORT = "PORT";
  public static final String CATEGORIE_SUPERMARCHES = "SUPERMARCHES";

  /** Coût port/kg proposé pour la commande (client et adresse de livraison). */
  public BigDecimal coutPortDefaut(SaleOrder commande) {
    Company societe = commande.getCompany();
    if (societe == null) {
      return null;
    }
    if (societe.getId() != null) {
      societe = Beans.get(CompanyRepository.class).find(societe.getId());
    }
    BigDecimal standard = societe.getTarifTransportKg();
    BigDecimal corse = societe.getTarifTransportCorseKg();
    if (estCorse(commande) && positif(corse)) {
      return corse;
    }
    return standard;
  }

  public boolean estCorse(SaleOrder commande) {
    Partner client = commande.getClientPartner();
    if (client != null
        && client.getFiscalPosition() != null
        && "CORSE".equalsIgnoreCase(client.getFiscalPosition().getCode())) {
      return true;
    }
    if (commande.getFiscalPosition() != null
        && "CORSE".equalsIgnoreCase(commande.getFiscalPosition().getCode())) {
      return true;
    }
    Address livraison = commande.getDeliveryAddress();
    String cp = livraison != null ? livraison.getZip() : null;
    return cp != null && cp.trim().startsWith("20") && cp.trim().length() == 5;
  }

  public boolean estSupermarche(Partner client) {
    return client != null
        && client.getPartnerCategory() != null
        && CATEGORIE_SUPERMARCHES.equalsIgnoreCase(client.getPartnerCategory().getName());
  }

  /** Coût port/kg d'une ligne : prix négocié client-produit en vigueur, sinon celui de la commande. */
  public BigDecimal coutPortLigne(SaleOrder commande, Product produit) {
    if (produit == null || CODE_ARTICLE_PORT.equals(produit.getCode())) {
      return BigDecimal.ZERO;
    }
    Partner client = commande != null ? commande.getClientPartner() : null;
    if (client != null && client.getId() != null && produit.getId() != null) {
      LocalDate jour =
          commande.getCreationDate() != null ? commande.getCreationDate() : LocalDate.now();
      Query<PrixNegocie> q =
          Query.of(PrixNegocie.class)
              .filter(
                  "self.client.id = :client AND self.product.id = :produit"
                      + " AND self.coutPortKg > 0"
                      + " AND (self.dateDebNeg IS NULL OR self.dateDebNeg <= :jour)"
                      + " AND (self.dateFinNeg IS NULL OR self.dateFinNeg >= :jour)")
              .bind("client", client.getId())
              .bind("produit", produit.getId())
              .bind("jour", jour)
              .order("-dateDebNeg");
      PrixNegocie negocie = q.fetchOne();
      if (negocie != null) {
        return negocie.getCoutPortKg();
      }
    }
    BigDecimal cout = commande != null ? commande.getCoutPortKg() : null;
    return cout != null ? cout : BigDecimal.ZERO;
  }

  /** P.R. net de la ligne : (PR + congélation) × (1 + (RFA + Commission) / 100) + coût port/kg. */
  public BigDecimal prixRevientNet(SaleOrderLine ligne) {
    BigDecimal pr = zero(ligne.getPrixRevient());
    BigDecimal cong = zero(ligne.getFraisCongelation());
    BigDecimal coef =
        BigDecimal.ONE.add(
            zero(ligne.getTauxRFA())
                .add(zero(ligne.getTauxCommission()))
                .divide(new BigDecimal("100"), 6, RoundingMode.HALF_UP));
    return pr.add(cong)
        .multiply(coef)
        .add(zero(ligne.getCoutPortKg()))
        .setScale(4, RoundingMode.HALF_UP);
  }

  /** Marge de la ligne à partir de son P.R. net (même calcul que l'écran de la ligne). */
  public void calculerMarge(SaleOrderLine ligne) {
    BigDecimal exTax = zero(ligne.getExTaxTotal());
    BigDecimal coutTotal =
        zero(ligne.getPrixRevientNet()).multiply(zero(ligne.getQty())).setScale(2, RoundingMode.HALF_UP);
    BigDecimal marge = exTax.subtract(coutTotal).setScale(2, RoundingMode.HALF_UP);
    ligne.setSubTotalGrossMargin(marge);
    ligne.setSubMarginRate(
        exTax.signum() != 0
            ? marge.multiply(new BigDecimal("100")).divide(exTax, 2, RoundingMode.HALF_UP)
            : BigDecimal.ZERO);
    ligne.setSubTotalMarkup(
        coutTotal.signum() != 0
            ? marge.multiply(new BigDecimal("100")).divide(coutTotal, 2, RoundingMode.HALF_UP)
            : BigDecimal.ZERO);
  }

  /**
   * Applique le transport sur les lignes de la commande (objet de l'écran, non enregistré) : coût
   * port/kg des lignes recalculé si demandé, coût ajouté au prix unitaire si « Transport inclus
   * dans les prix » est coché (retiré sinon), puis P.R. net, marges et totaux recalculés.
   *
   * @param recalculerCout true quand le coût port/kg de la commande vient de changer
   */
  public void appliquerTransport(SaleOrder commande, boolean recalculerCout)
      throws AxelorException {
    if (commande.getSaleOrderLineList() == null) {
      return;
    }
    boolean inclus = Boolean.TRUE.equals(commande.getTransportInclusPrix());
    for (SaleOrderLine ligne : commande.getSaleOrderLineList()) {
      if (ligne.getProduct() == null || CODE_ARTICLE_PORT.equals(ligne.getProduct().getCode())) {
        continue;
      }
      if (recalculerCout) {
        ligne.setCoutPortKg(coutPortLigne(commande, ligne.getProduct()));
      }
      BigDecimal cible = inclus ? zero(ligne.getCoutPortKg()) : BigDecimal.ZERO;
      if (zero(ligne.getSurcoutTransport()).compareTo(cible) != 0) {
        changerPrix(commande, ligne, prixSansSurcout(ligne).add(cible), cible);
      }
      ligne.setPrixRevientNet(prixRevientNet(ligne));
      calculerMarge(ligne);
    }
    Beans.get(SaleOrderComputeService.class).computeSaleOrder(commande);
    BigDecimal totalMarge = BigDecimal.ZERO;
    for (SaleOrderLine ligne : commande.getSaleOrderLineList()) {
      totalMarge = totalMarge.add(zero(ligne.getSubTotalGrossMargin()));
    }
    commande.setTotalGrossMargin(totalMarge);
    BigDecimal totalHt = zero(commande.getExTaxTotal());
    commande.setMarginRate(
        totalHt.signum() != 0
            ? totalMarge.multiply(new BigDecimal("100")).divide(totalHt, 2, RoundingMode.HALF_UP)
            : BigDecimal.ZERO);
  }

  protected BigDecimal prixSansSurcout(SaleOrderLine ligne) {
    return zero(ligne.getPrice()).subtract(zero(ligne.getSurcoutTransport()));
  }

  protected void changerPrix(
      SaleOrder commande, SaleOrderLine ligne, BigDecimal prix, BigDecimal surcout)
      throws AxelorException {
    ligne.setPrice(prix);
    ligne.setSurcoutTransport(surcout);
    Beans.get(SaleOrderLineComputeService.class).computeValues(commande, ligne);
  }

  protected boolean positif(BigDecimal v) {
    return v != null && v.signum() > 0;
  }

  protected BigDecimal zero(BigDecimal v) {
    return v != null ? v : BigDecimal.ZERO;
  }
}
