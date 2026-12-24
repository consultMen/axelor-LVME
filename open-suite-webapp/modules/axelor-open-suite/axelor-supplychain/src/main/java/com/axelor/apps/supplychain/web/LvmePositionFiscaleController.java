package com.axelor.apps.supplychain.web;

import com.axelor.apps.base.db.Partner;
import com.axelor.apps.base.service.exception.TraceBackService;
import com.axelor.apps.supplychain.service.LvmePositionFiscaleService;
import com.axelor.inject.Beans;
import com.axelor.rpc.ActionRequest;
import com.axelor.rpc.ActionResponse;

/**
 * LVME (réunion du 23/12/2026) : TVA selon le pays du tiers. La position fiscale est déduite du
 * pays de l'adresse principale (modifiable à la main) et le pays est obligatoire pour un client ou
 * un fournisseur.
 */
public class LvmePositionFiscaleController {

  /** Changement des adresses postales : position fiscale recalculée d'après le pays. */
  public void changementAdresse(ActionRequest request, ActionResponse response) {
    try {
      Partner partner = partenaire(request);
      if (Beans.get(LvmePositionFiscaleService.class).pays(partner) == null) {
        return;
      }
      response.setValue(
          "fiscalPosition", Beans.get(LvmePositionFiscaleService.class).position(partner));
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  /**
   * Enregistrement : pays obligatoire pour un client / fournisseur ; position fiscale déduite du
   * pays si elle est vide.
   */
  public void controleEnregistrement(ActionRequest request, ActionResponse response) {
    try {
      Partner partner = partenaire(request);
      boolean tiers =
          Boolean.TRUE.equals(partner.getIsCustomer())
              || Boolean.TRUE.equals(partner.getIsSupplier());
      if (!tiers || Boolean.TRUE.equals(partner.getIsContact())) {
        return;
      }
      LvmePositionFiscaleService service = Beans.get(LvmePositionFiscaleService.class);
      if (service.pays(partner) == null) {
        response.setError(
            "Le pays est obligatoire pour un client ou un fournisseur : renseignez l'adresse"
                + " principale avec son pays (il sert à choisir la TVA).");
        return;
      }
      if (partner.getFiscalPosition() == null) {
        response.setValue("fiscalPosition", service.position(partner));
      }
    } catch (Exception e) {
      TraceBackService.trace(response, e);
    }
  }

  protected Partner partenaire(ActionRequest request) {
    return request.getContext().asType(Partner.class);
  }
}
