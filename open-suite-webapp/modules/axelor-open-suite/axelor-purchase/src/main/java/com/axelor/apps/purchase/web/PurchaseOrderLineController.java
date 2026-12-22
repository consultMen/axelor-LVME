/*
 * Axelor Business Solutions
 *
 * Copyright (C) 2005-2025 Axelor (<http://axelor.com>).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as
 * published by the Free Software Foundation, either version 3 of the
 * License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */
package com.axelor.apps.purchase.web;

import com.axelor.apps.account.db.TaxLine;
import com.axelor.apps.base.AxelorException;
import com.axelor.apps.base.db.Company;
import com.axelor.apps.base.db.Partner;
import com.axelor.apps.base.db.Product;
import com.axelor.apps.base.db.repo.BlockingRepository;
import com.axelor.apps.base.db.repo.PriceListLineRepository;
import com.axelor.apps.base.service.BlockingService;
import com.axelor.apps.base.service.InternationalService;
import com.axelor.apps.base.service.ProductCompanyService;
import com.axelor.apps.base.service.app.AppBaseService;
import com.axelor.apps.base.service.exception.TraceBackService;
import com.axelor.apps.base.service.tax.TaxService;
import com.axelor.apps.purchase.db.Conditionnement;
import com.axelor.apps.purchase.db.PurchaseOrder;
import com.axelor.apps.purchase.db.PurchaseOrderLine;
import com.axelor.apps.purchase.db.SupplierCatalog;
import com.axelor.apps.purchase.db.repo.PurchaseOrderLineRepository;
import com.axelor.apps.purchase.db.repo.PurchaseOrderRepository;
import com.axelor.apps.purchase.service.PurchaseOrderLineDuplicateService;
import com.axelor.apps.purchase.service.PurchaseOrderLineService;
import com.axelor.apps.purchase.service.PurchaseOrderLineWarningService;
import com.axelor.apps.purchase.service.SupplierCatalogService;
import com.axelor.apps.purchase.service.app.AppPurchaseService;
import com.axelor.db.mapper.Mapper;
import com.axelor.inject.Beans;
import com.axelor.rpc.ActionRequest;
import com.axelor.rpc.ActionResponse;
import com.axelor.rpc.Context;
import com.google.common.base.Strings;
import com.google.inject.Singleton;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;
import org.apache.commons.collections.CollectionUtils;

@Singleton
public class PurchaseOrderLineController {

  public void compute(ActionRequest request, ActionResponse response) {
    try {
      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder purchaseOrder = this.getPurchaseOrder(context);

      Map<String, BigDecimal> map =
          Beans.get(PurchaseOrderLineService.class).compute(purchaseOrderLine, purchaseOrder);
      response.setValues(map);
      response.setAttr(
          "priceDiscounted",
          "hidden",
          map.getOrDefault("priceDiscounted", BigDecimal.ZERO)
                  .compareTo(
                      purchaseOrder.getInAti()
                          ? purchaseOrderLine.getInTaxPrice()
                          : purchaseOrderLine.getPrice())
              == 0);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void getProductInformation(ActionRequest request, ActionResponse response) {
    try {
      PurchaseOrderLineService service = Beans.get(PurchaseOrderLineService.class);

      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder purchaseOrder = this.getPurchaseOrder(context);
      Product product = purchaseOrderLine.getProduct();

      this.resetProductInformation(response);
      response.setValues(service.reset(purchaseOrderLine));

      if (purchaseOrder == null || product == null) {
        return;
      }

      purchaseOrderLine.setPurchaseOrder(purchaseOrder);
      service.fill(purchaseOrderLine, purchaseOrder);
      response.setValues(purchaseOrderLine);

    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void resetProductInformation(ActionResponse response) {
    response.setAttr("qtyLimitNotRespectedLabel", "hidden", true);
    response.setAttr("multipleQtyNotRespectedLabel", "hidden", true);
  }

  public void getTaxEquiv(ActionRequest request, ActionResponse response) {
    try {
      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder purchaseOrder = getPurchaseOrder(context);

      response.setValues(
          Beans.get(PurchaseOrderLineService.class).recomputeTax(purchaseOrder, purchaseOrderLine));
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void updateProductInformation(ActionRequest request, ActionResponse response) {

    Context context = request.getContext();

    AppBaseService appBaseService = Beans.get(AppBaseService.class);

    PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);

    PurchaseOrder purchaseOrder = this.getPurchaseOrder(context);

    if (purchaseOrder == null || purchaseOrderLine.getProduct() == null) {
      return;
    }

    try {
      PurchaseOrderLineService purchaseOrderLineService = Beans.get(PurchaseOrderLineService.class);
      TaxService taxService = Beans.get(TaxService.class);

      BigDecimal price =
          purchaseOrderLine.getProduct().getInAti()
              ? purchaseOrderLineService.getInTaxUnitPrice(
                  purchaseOrder, purchaseOrderLine, purchaseOrderLine.getTaxLineSet())
              : purchaseOrderLineService.getExTaxUnitPrice(
                  purchaseOrder, purchaseOrderLine, purchaseOrderLine.getTaxLineSet());

      Map<String, Object> catalogInfo =
          purchaseOrderLineService.updateInfoFromCatalog(purchaseOrder, purchaseOrderLine);

      Product product = purchaseOrderLine.getProduct();
      String productName = null;
      String productCode = null;
      ProductCompanyService productCompanyService = Beans.get(ProductCompanyService.class);
      if (catalogInfo != null) {
        productName =
            catalogInfo.get("productName") != null
                ? (String) catalogInfo.get("productName")
                : (String) productCompanyService.get(product, "name", purchaseOrder.getCompany());
        productCode =
            catalogInfo.get("productCode") != null
                ? (String) catalogInfo.get("productCode")
                : (String) productCompanyService.get(product, "code", purchaseOrder.getCompany());
      } else {
        productName =
            (String) productCompanyService.get(product, "name", purchaseOrder.getCompany());
        productCode =
            (String) productCompanyService.get(product, "code", purchaseOrder.getCompany());
      }
      if (purchaseOrderLine.getProductName() == null) {
        response.setValue("productName", productName);
      }
      if (purchaseOrderLine.getProductCode() == null) {
        response.setValue("productCode", productCode);
      }

      Map<String, Object> discounts =
          purchaseOrderLineService.getDiscountsFromPriceLists(
              purchaseOrder, purchaseOrderLine, price);

      if (discounts != null) {
        if (purchaseOrderLine.getProduct().getInAti() != purchaseOrder.getInAti()
            && (Integer) discounts.get("discountTypeSelect")
                != PriceListLineRepository.AMOUNT_TYPE_PERCENT) {
          response.setValue(
              "discountAmount",
              taxService.convertUnitPrice(
                  purchaseOrderLine.getProduct().getInAti(),
                  purchaseOrderLine.getTaxLineSet(),
                  (BigDecimal) discounts.get("discountAmount"),
                  appBaseService.getNbDecimalDigitForUnitPrice()));
        } else {
          response.setValue("discountAmount", discounts.get("discountAmount"));
        }
        response.setValue("discountTypeSelect", discounts.get("discountTypeSelect"));
      }

    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /**
   * Update the ex. tax unit price of an invoice line from its in. tax unit price.
   *
   * @param request
   * @param response
   */
  public void updatePrice(ActionRequest request, ActionResponse response) {
    Context context = request.getContext();

    PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);

    try {
      BigDecimal inTaxPrice = purchaseOrderLine.getInTaxPrice();
      Set<TaxLine> taxLineSet = purchaseOrderLine.getTaxLineSet();

      response.setValue(
          "price",
          Beans.get(TaxService.class)
              .convertUnitPrice(
                  true,
                  taxLineSet,
                  inTaxPrice,
                  Beans.get(AppBaseService.class).getNbDecimalDigitForUnitPrice()));
    } catch (Exception e) {
      response.setInfo(e.getMessage());
    }
  }

  /**
   * Update the in. tax unit price of an invoice line from its ex. tax unit price.
   *
   * @param request
   * @param response
   */
  public void updateInTaxPrice(ActionRequest request, ActionResponse response) {
    Context context = request.getContext();

    PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);

    try {
      BigDecimal exTaxPrice = purchaseOrderLine.getPrice();
      Set<TaxLine> taxLineSet = purchaseOrderLine.getTaxLineSet();

      response.setValue(
          "inTaxPrice",
          Beans.get(TaxService.class)
              .convertUnitPrice(
                  false,
                  taxLineSet,
                  exTaxPrice,
                  Beans.get(AppBaseService.class).getNbDecimalDigitForUnitPrice()));
    } catch (Exception e) {
      response.setInfo(e.getMessage());
    }
  }

  public void convertUnitPrice(ActionRequest request, ActionResponse response) {

    Context context = request.getContext();

    PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);

    PurchaseOrder purchaseOrder = this.getPurchaseOrder(context);

    if (purchaseOrder == null
        || purchaseOrderLine.getProduct() == null
        || purchaseOrderLine.getPrice() == null
        || purchaseOrderLine.getInTaxPrice() == null
        || CollectionUtils.isEmpty(purchaseOrderLine.getTaxLineSet())) {
      return;
    }

    try {
      BigDecimal price = purchaseOrderLine.getPrice();
      BigDecimal inTaxPrice =
          price.add(
              price.multiply(
                  Beans.get(TaxService.class).getTotalTaxRate(purchaseOrderLine.getTaxLineSet())));

      response.setValue("inTaxPrice", inTaxPrice);

    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void computePackaging(ActionRequest request, ActionResponse response) {

    PurchaseOrderLine line = request.getContext().asType(PurchaseOrderLine.class);
    Conditionnement c = line.getConditionnement();

    BigDecimal nbColis = line.getNbColis() == null ? BigDecimal.ZERO : line.getNbColis();

    if (c == null) {
      response.setValue("poidsParColis", BigDecimal.ZERO);
      response.setValue("poidsParColisNet", BigDecimal.ZERO);
      response.setValue("nbUnitesParColis", BigDecimal.ZERO);
      response.setValue("coefPoidsNet", BigDecimal.ONE);
      response.setValue("qty", BigDecimal.ZERO);
      response.setValue("unitesTot", BigDecimal.ZERO);
      response.setValue("poidsTotalNet", BigDecimal.ZERO);
      line.setPoidsParColis(BigDecimal.ZERO);
      line.setNbUnitesParColis(BigDecimal.ZERO);
      line.setQty(BigDecimal.ZERO);
      line.setUnitesTot(BigDecimal.ZERO);
      computeAmounts(request, response, line);
      return;
    }
    BigDecimal poidsParColis =
        c.getPoidsParColis() == null ? BigDecimal.ZERO : c.getPoidsParColis();
    // LVME (recette, remarque 20) : comme GESCOM, le poids du colis vient d'abord du catalogue du
    // fournisseur (même article, même conditionnement) ; à défaut, du conditionnement. Formules inchangées.
    BigDecimal poidsCatalogue = lvmePoidsColisCatalogue(request, line, c);
    if (poidsCatalogue != null) {
      poidsParColis = poidsCatalogue;
    }
    BigDecimal nbUnitesParColis =
        c.getUnitesParColis() == null ? BigDecimal.ZERO : c.getUnitesParColis();
    BigDecimal coefPoidsNet = c.getCoefPoidsNet() == null ? BigDecimal.ONE : c.getCoefPoidsNet();
    BigDecimal poidsTotalBrut = nbColis.multiply(poidsParColis).setScale(2, RoundingMode.HALF_UP);
    BigDecimal unitesTot = nbColis.multiply(nbUnitesParColis).setScale(2, RoundingMode.HALF_UP);
    BigDecimal poidsParColisNet =
        poidsParColis.multiply(coefPoidsNet).setScale(3, RoundingMode.HALF_UP);
    BigDecimal poidsTotalNet = nbColis.multiply(poidsParColisNet).setScale(3, RoundingMode.HALF_UP);
    response.setValue("poidsParColis", poidsParColis);
    response.setValue("nbUnitesParColis", nbUnitesParColis);
    response.setValue("coefPoidsNet", coefPoidsNet);
    response.setValue("poidsParColisNet", poidsParColisNet);
    response.setValue("qty", poidsTotalBrut);
    response.setValue("unitesTot", unitesTot);
    response.setValue("poidsTotalNet", poidsTotalNet);

    // LVME : colis / poids viennent d'être recalculés, le montant HT doit suivre
    // (sinon il reste à 0 tant qu'on ne retouche pas le prix d'achat)
    line.setPoidsParColis(poidsParColis);
    line.setNbUnitesParColis(nbUnitesParColis);
    line.setCoefPoidsNet(coefPoidsNet);
    line.setPoidsParColisNet(poidsParColisNet);
    line.setQty(poidsTotalBrut);
    line.setUnitesTot(unitesTot);
    line.setPoidsTotalNet(poidsTotalNet);
    computeAmounts(request, response, line);
  }

  protected void computeAmounts(
      ActionRequest request, ActionResponse response, PurchaseOrderLine line) {
    try {
      PurchaseOrder purchaseOrder = this.getPurchaseOrder(request.getContext());
      if (purchaseOrder == null || line.getPrice() == null) {
        return;
      }
      Map<String, BigDecimal> amounts =
          Beans.get(PurchaseOrderLineService.class).compute(line, purchaseOrder);
      // une valeur à la fois : setValues remplacerait les poids déjà renvoyés
      amounts.forEach(response::setValue);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /**
   * LVME : poids du colis du catalogue fournisseur pour le fournisseur de la commande, l'article et le
   * conditionnement de la ligne (null si absent ou à 0).
   */
  protected BigDecimal lvmePoidsColisCatalogue(
      ActionRequest request, PurchaseOrderLine line, Conditionnement c) {
    if (line.getProduct() == null || c == null) {
      return null;
    }
    Partner fournisseur = null;
    Context parent = request.getContext().getParent();
    if (parent != null && parent.getContextClass() == PurchaseOrder.class) {
      fournisseur = parent.asType(PurchaseOrder.class).getSupplierPartner();
    }
    if (fournisseur == null && line.getPurchaseOrder() != null) {
      fournisseur = line.getPurchaseOrder().getSupplierPartner();
    }
    if (fournisseur == null || fournisseur.getId() == null) {
      return null;
    }
    List<BigDecimal> poids =
        com.axelor.db.JPA.em()
            .createQuery(
                "SELECT sc.poidsColis FROM SupplierCatalog sc WHERE sc.product.id = :p"
                    + " AND sc.supplierPartner.id = :f AND sc.conditionnement.id = :c"
                    + " AND sc.poidsColis > 0 ORDER BY sc.id DESC",
                BigDecimal.class)
            .setParameter("p", line.getProduct().getId())
            .setParameter("f", fournisseur.getId())
            .setParameter("c", c.getId())
            .setMaxResults(1)
            .getResultList();
    return poids.isEmpty() ? null : poids.get(0);
  }

  public PurchaseOrder getPurchaseOrder(Context context) {

    Context parentContext = context.getParent();
    PurchaseOrder purchaseOrder = null;

    if (parentContext != null && parentContext.getContextClass() == PurchaseOrder.class) {

      purchaseOrder = parentContext.asType(PurchaseOrder.class);
      if (!parentContext.getContextClass().toString().equals(PurchaseOrder.class.toString())) {

        PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);

        purchaseOrder = purchaseOrderLine.getPurchaseOrder();
      }

    } else {
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      purchaseOrder = purchaseOrderLine.getPurchaseOrder();
    }

    return purchaseOrder;
  }

  public void emptyLine(ActionRequest request, ActionResponse response) {
    try {
      PurchaseOrderLine purchaseOrderLine = request.getContext().asType(PurchaseOrderLine.class);
      if (purchaseOrderLine.getIsTitleLine()) {
        Map<String, Object> newPurchaseOrderLine = Mapper.toMap(new PurchaseOrderLine());
        newPurchaseOrderLine.put("qty", BigDecimal.ZERO);
        newPurchaseOrderLine.put("id", purchaseOrderLine.getId());
        newPurchaseOrderLine.put("version", purchaseOrderLine.getVersion());
        newPurchaseOrderLine.put("isTitleLine", true);
        response.setValues(newPurchaseOrderLine);
      }
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void checkQty(ActionRequest request, ActionResponse response) {
    try {
      SupplierCatalogService supplierCatalogService = Beans.get(SupplierCatalogService.class);
      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder purchaseOrder = getPurchaseOrder(context);
      Company company = purchaseOrder.getCompany();
      Partner supplierPartner = purchaseOrder.getSupplierPartner();

      if (!supplierCatalogService.checkMinQty(
          purchaseOrderLine.getProduct(),
          supplierPartner,
          company,
          purchaseOrderLine.getQty(),
          request,
          response)) {
        supplierCatalogService.checkMaxQty(
            purchaseOrderLine.getProduct(),
            supplierPartner,
            company,
            purchaseOrderLine.getQty(),
            request,
            response);
      }

      Beans.get(PurchaseOrderLineService.class)
          .checkMultipleQty(company, supplierPartner, purchaseOrderLine, response);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /**
   * Called on supplier partner select. Set the domain for the field supplierPartner
   *
   * @param request
   * @param response
   */
  public void supplierPartnerDomain(ActionRequest request, ActionResponse response) {
    PurchaseOrderLine purchaseOrderLine = request.getContext().asType(PurchaseOrderLine.class);

    PurchaseOrder purchaseOrder = request.getContext().getParent().asType(PurchaseOrder.class);
    if (purchaseOrder.getId() != null) {
      purchaseOrder = purchaseOrderLine.getPurchaseOrder();
    }
    Company company = purchaseOrder.getCompany();

    String domain = "";
    if (Beans.get(AppPurchaseService.class).getAppPurchase().getManageSupplierCatalog()
        && purchaseOrderLine.getProduct() != null
        && !purchaseOrderLine.getProduct().getSupplierCatalogList().isEmpty()) {
      if (company.getPartner() != null) {
        domain += "self.id != " + company.getPartner().getId() + " AND ";
      }
      domain +=
          "self.id IN "
              + purchaseOrderLine.getProduct().getSupplierCatalogList().stream()
                  .map(s -> s.getSupplierPartner().getId())
                  .collect(Collectors.toList())
                  .toString()
                  .replace('[', '(')
                  .replace(']', ')');

      String blockedPartnerQuery =
          Beans.get(BlockingService.class)
              .listOfBlockedPartner(company, BlockingRepository.PURCHASE_BLOCKING);

      if (!Strings.isNullOrEmpty(blockedPartnerQuery)) {
        domain += String.format(" AND self.id NOT in (%s)", blockedPartnerQuery);
      }
    } else {
      domain += "self.id = 0";
    }

    domain += " AND " + company.getId() + " in (SELECT id FROM self.companySet)";

    response.setAttr("supplierPartner", "domain", domain);
  }

  public void checkDifferentSupplier(ActionRequest request, ActionResponse response) {
    try {
      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder purchaseOrder = getPurchaseOrder(context);
      PurchaseOrderLineService service = Beans.get(PurchaseOrderLineService.class);

      service.checkDifferentSupplier(purchaseOrder, purchaseOrderLine, response);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void translateProductDescriptionAndName(ActionRequest request, ActionResponse response) {
    try {
      Context context = request.getContext();
      InternationalService internationalService = Beans.get(InternationalService.class);
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrder parent = this.getPurchaseOrder(context);
      Partner partner = parent.getSupplierPartner();
      Company company = parent.getCompany();
      Product product = purchaseOrderLine.getProduct();

      SupplierCatalog supplierCatalog =
          Beans.get(SupplierCatalogService.class).getSupplierCatalog(product, partner, company);

      if (supplierCatalog == null && product != null) {
        Map<String, String> translation =
            internationalService.getProductDescriptionAndNameTranslation(product, partner);

        String description = translation.get("description");
        String productName = translation.get("productName");

        if (description != null
            && !description.isEmpty()
            && productName != null
            && !productName.isEmpty()) {
          response.setValue("description", description);
          response.setValue("productName", productName);
        }
      }

    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  public void differentUnitMessage(ActionRequest request, ActionResponse response)
      throws AxelorException {
    Context context = request.getContext();
    PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
    PurchaseOrder purchaseOrder = this.getPurchaseOrder(context);

    response.setAttr(
        "$unitWarningMessage",
        "hidden",
        !Beans.get(PurchaseOrderLineWarningService.class)
            .checkSupplierCatalogUnit(purchaseOrderLine, purchaseOrder));
  }

  public void duplicateLine(ActionRequest request, ActionResponse response) {
    try {
      Context context = request.getContext();
      PurchaseOrderLine purchaseOrderLine = context.asType(PurchaseOrderLine.class);
      PurchaseOrderLine lineToCopy =
          purchaseOrderLine.getId() != null
              ? Beans.get(PurchaseOrderLineRepository.class).find(purchaseOrderLine.getId())
              : findSavedLine(context, purchaseOrderLine);
      if (lineToCopy == null) {
        response.setInfo("Enregistrez la commande puis dupliquez la ligne.");
        return;
      }
      Beans.get(PurchaseOrderLineDuplicateService.class).duplicateLine(lineToCopy);
      // LVME : recharge complète de l'onglet (le rechargement partiel depuis la ligne laissait
      // fournisseur / société / devise vides à l'écran, puis l'enregistrement échouait)
      response.setSignal("refresh-tab", true);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /**
   * LVME : ligne saisie mais pas encore enregistrée au moment du clic. Le bouton enregistre d'abord
   * la commande ; on retrouve alors la ligne dans la commande enregistrée (même article, même
   * libellé, même n° d'ordre s'il est connu ; la plus récente si plusieurs correspondent).
   */
  protected PurchaseOrderLine findSavedLine(Context context, PurchaseOrderLine line) {
    Context parent = context.getParent();
    if (parent == null || parent.get("id") == null) {
      return null;
    }
    PurchaseOrder purchaseOrder =
        Beans.get(PurchaseOrderRepository.class).find(Long.valueOf(parent.get("id").toString()));
    if (purchaseOrder == null || purchaseOrder.getPurchaseOrderLineList() == null) {
      return null;
    }
    Long productId = line.getProduct() != null ? line.getProduct().getId() : null;
    List<PurchaseOrderLine> candidates =
        purchaseOrder.getPurchaseOrderLineList().stream()
            .filter(
                l ->
                    Objects.equals(
                        l.getProduct() != null ? l.getProduct().getId() : null, productId))
            .filter(l -> Objects.equals(l.getProductName(), line.getProductName()))
            .collect(Collectors.toList());
    // n° d'ordre utilisé seulement s'il est déjà attribué à l'écran (les lignes de vente ne sont
    // numérotées qu'à l'enregistrement)
    if (line.getSequence() != null && line.getSequence() > 0) {
      List<PurchaseOrderLine> sameSequence =
          candidates.stream()
              .filter(l -> Objects.equals(l.getSequence(), line.getSequence()))
              .collect(Collectors.toList());
      if (!sameSequence.isEmpty()) {
        candidates = sameSequence;
      }
    }
    return candidates.stream().max(Comparator.comparing(PurchaseOrderLine::getId)).orElse(null);
  }
}
