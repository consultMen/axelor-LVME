package com.axelor.apps.supplychain.web;

import com.axelor.apps.base.service.exception.TraceBackService;
import com.axelor.apps.sale.db.SaleOrder;
import com.axelor.apps.supplychain.service.LvmeTransportService;
import com.axelor.inject.Beans;
import com.axelor.rpc.ActionRequest;
import com.axelor.rpc.ActionResponse;
import com.axelor.db.mapper.Mapper;
import java.math.BigDecimal;

/**
 * LVME REC-037 : frais de transport sur la commande client. Tout se calcule sur l'écran, sans
 * bouton : le commercial modifie le coût port/kg ou la case « Transport inclus dans les prix ».
 */
public class LvmeTransportController {

  /** Choix du client : coût port/kg proposé, transport inclus d'office pour un supermarché. */
  public void choixClient(ActionRequest request, ActionResponse response) {
    try {
      SaleOrder commande = request.getContext().asType(SaleOrder.class);
      LvmeTransportService service = Beans.get(LvmeTransportService.class);
      BigDecimal cout = service.coutPortDefaut(commande);
      if (cout != null) {
        response.setValue("coutPortKg", cout);
      }
      response.setValue("transportInclusPrix", service.estSupermarche(commande.getClientPartner()));
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /** Changement d'adresse de livraison : coût port/kg proposé (Corse ou standard). */
  public void coutPortDefaut(ActionRequest request, ActionResponse response) {
    try {
      SaleOrder commande = request.getContext().asType(SaleOrder.class);
      BigDecimal cout = Beans.get(LvmeTransportService.class).coutPortDefaut(commande);
      if (cout != null) {
        response.setValue("coutPortKg", cout);
      }
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /** Coût port/kg de la commande modifié : recopié sur les lignes, prix et marges recalculés. */
  public void coutPortModifie(ActionRequest request, ActionResponse response) {
    appliquer(request, response, true);
  }

  /** Ligne ajoutée / modifiée ou case « Transport inclus » changée : prix et marges recalculés. */
  public void appliquerTransport(ActionRequest request, ActionResponse response) {
    appliquer(request, response, false);
  }

  protected void appliquer(ActionRequest request, ActionResponse response, boolean recalculerCout) {
    try {
      SaleOrder commande = request.getContext().asType(SaleOrder.class);
      if (commande == null || commande.getSaleOrderLineList() == null) {
        return;
      }
      Beans.get(LvmeTransportService.class).appliquerTransport(commande, recalculerCout);
      response.setValues(Mapper.toMap(commande));
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }
}
