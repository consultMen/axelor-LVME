package com.axelor.apps.supplychain.service;

import com.axelor.apps.base.AxelorException;
import com.axelor.apps.base.db.CancelReason;
import com.axelor.apps.base.db.repo.TraceBackRepository;
import com.axelor.apps.sale.db.SaleOrder;
import com.axelor.apps.sale.db.SaleOrderLine;
import com.axelor.apps.sale.db.repo.SaleOrderRepository;
import com.axelor.apps.stock.db.StockMove;
import com.axelor.apps.stock.db.repo.StockMoveRepository;
import com.axelor.apps.stock.service.StockMoveService;
import com.axelor.inject.Beans;
import com.google.common.base.Strings;
import com.google.inject.persist.Transactional;
import java.math.BigDecimal;
import java.util.List;

/**
 * LVME (recette, remarque 4) : annulation d'une commande client confirmée qui ne peut pas être
 * servie (rupture de stock, annulation du client…). Axelor n'annule que les devis : ici la commande
 * confirmée est annulée si rien n'est livré ni facturé ; ses BL prévus sont annulés, ce qui libère
 * les colis réservés sur les lots pour les autres clients. Le motif est obligatoire.
 */
public class LvmeAnnulationCommandeService {

  /** Raison du refus d'annuler, ou null si la commande peut être annulée. */
  public String refus(SaleOrder saleOrder) {
    if (saleOrder == null || saleOrder.getId() == null) {
      return "Commande introuvable.";
    }
    if (saleOrder.getStatusSelect() == null
        || saleOrder.getStatusSelect() != SaleOrderRepository.STATUS_ORDER_CONFIRMED) {
      return "Seule une commande confirmée s'annule ici (un devis s'annule avec le bouton Annuler).";
    }
    if (Boolean.TRUE.equals(saleOrder.getOrderBeingEdited())) {
      return "La commande est en cours de modification : validez ou abandonnez les modifications"
          + " avant de l'annuler.";
    }
    if (positif(saleOrder.getAmountInvoiced())) {
      return "La commande est déjà facturée (en tout ou partie) : elle ne peut pas être annulée,"
          + " il faut passer par un avoir.";
    }
    if (saleOrder.getSaleOrderLineList() != null) {
      for (SaleOrderLine line : saleOrder.getSaleOrderLineList()) {
        if (positif(line.getDeliveredQty())) {
          return "La commande est déjà livrée (en tout ou partie) : elle ne peut pas être annulée.";
        }
        if (positif(line.getAmountInvoiced())) {
          return "La commande est déjà facturée (en tout ou partie) : elle ne peut pas être"
              + " annulée, il faut passer par un avoir.";
        }
      }
    }
    for (StockMove stockMove : bls(saleOrder)) {
      if (stockMove.getStatusSelect() != null
          && stockMove.getStatusSelect() == StockMoveRepository.STATUS_REALIZED) {
        return "Le BL "
            + stockMove.getStockMoveSeq()
            + " est déjà réalisé : la commande ne peut pas être annulée.";
      }
    }
    return null;
  }

  @Transactional(rollbackOn = {Exception.class})
  public void annuler(SaleOrder saleOrder, CancelReason cancelReason, String cancelReasonStr)
      throws AxelorException {
    String refus = refus(saleOrder);
    if (refus != null) {
      throw new AxelorException(TraceBackRepository.CATEGORY_INCONSISTENCY, refus);
    }
    if (cancelReason == null) {
      throw new AxelorException(
          TraceBackRepository.CATEGORY_MISSING_FIELD, "Choisissez le motif de l'annulation.");
    }

    // BL prévus ou brouillons de la commande : annulés (libère les colis réservés des lots)
    StockMoveService stockMoveService = Beans.get(StockMoveService.class);
    for (StockMove stockMove : bls(saleOrder)) {
      Integer statut = stockMove.getStatusSelect();
      // le motif (type « commande client ») reste sur la commande : Axelor refuse un motif d'un autre
      // type sur un BL (« Le type de motif d'annulation ne correspond pas avec le mouvement de stock »)
      if (statut != null && statut == StockMoveRepository.STATUS_PLANNED) {
        stockMoveService.cancel(stockMove);
      } else if (statut != null && statut == StockMoveRepository.STATUS_DRAFT) {
        stockMove.setStatusSelect(StockMoveRepository.STATUS_CANCELED);
      }
    }

    saleOrder.setStatusSelect(SaleOrderRepository.STATUS_CANCELED);
    saleOrder.setCancelReason(cancelReason);
    saleOrder.setCancelReasonStr(
        Strings.isNullOrEmpty(cancelReasonStr) ? cancelReason.getName() : cancelReasonStr);
    Beans.get(SaleOrderRepository.class).save(saleOrder);

    try {
      Beans.get(AccountingSituationSupplychainService.class)
          .updateUsedCredit(saleOrder.getClientPartner());
    } catch (Exception e) {
      // l'encours se recalcule aussi à la prochaine commande du client
    }
  }

  protected List<StockMove> bls(SaleOrder saleOrder) {
    return Beans.get(StockMoveRepository.class)
        .all()
        .filter("? MEMBER OF self.saleOrderSet", saleOrder.getId())
        .fetch();
  }

  protected boolean positif(BigDecimal valeur) {
    return valeur != null && valeur.signum() > 0;
  }
}
