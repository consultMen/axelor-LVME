package com.axelor.apps.supplychain.web;

import com.axelor.apps.base.db.CancelReason;
import com.axelor.apps.base.db.repo.CancelReasonRepository;
import com.axelor.apps.base.service.exception.TraceBackService;
import com.axelor.apps.sale.db.SaleOrder;
import com.axelor.apps.sale.db.repo.SaleOrderRepository;
import com.axelor.apps.supplychain.service.LvmeAnnulationCommandeService;
import com.axelor.inject.Beans;
import com.axelor.rpc.ActionRequest;
import com.axelor.rpc.ActionResponse;
import java.util.Map;

/**
 * LVME (recette, remarque 4) : bouton « Annuler la commande » d'une commande client confirmée
 * (voir {@link LvmeAnnulationCommandeService}).
 */
public class LvmeAnnulationCommandeController {

  /** Avant d'ouvrir la fenêtre du motif : refuse tout de suite si la commande est livrée/facturée. */
  public void verifier(ActionRequest request, ActionResponse response) {
    try {
      SaleOrder saleOrder = commande(request);
      String refus = Beans.get(LvmeAnnulationCommandeService.class).refus(saleOrder);
      if (refus != null) {
        response.setError(refus);
      }
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /** Fenêtre du motif : annule la commande. */
  public void annuler(ActionRequest request, ActionResponse response) {
    try {
      SaleOrder saleOrder = commande(request);
      SaleOrder contexte = request.getContext().asType(SaleOrder.class);
      CancelReason motif = contexte.getCancelReason();
      if (motif != null && motif.getId() != null) {
        motif = Beans.get(CancelReasonRepository.class).find(motif.getId());
      }
      Beans.get(LvmeAnnulationCommandeService.class)
          .annuler(saleOrder, motif, contexte.getCancelReasonStr());
      response.setInfo(
          "Commande " + saleOrder.getSaleOrderSeq() + " annulée : ses colis réservés sont libérés.");
      response.setCanClose(true);
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  protected SaleOrder commande(ActionRequest request) {
    Object id = request.getContext().get("id");
    if (id == null && request.getContext().get("_showRecord") != null) {
      id = request.getContext().get("_showRecord");
    }
    if (id == null && request.getContext().get("_parent") instanceof Map) {
      id = ((Map<?, ?>) request.getContext().get("_parent")).get("id");
    }
    return id == null
        ? null
        : Beans.get(SaleOrderRepository.class).find(Long.valueOf(id.toString()));
  }
}
