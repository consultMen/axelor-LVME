package com.axelor.apps.supplychain.service;

import com.axelor.apps.account.db.FiscalPosition;
import com.axelor.apps.base.db.Address;
import com.axelor.apps.base.db.Country;
import com.axelor.apps.base.db.Partner;
import com.axelor.apps.base.db.PartnerAddress;
import com.axelor.db.JPA;
import java.text.Normalizer;
import java.util.Locale;
import java.util.Set;

/**
 * LVME (réunion du 23/12/2026, « TVA à double clé ») : la TVA vient du produit et elle est corrigée
 * par la position fiscale du tiers, déduite du pays de son adresse principale.
 *
 * <ul>
 *   <li>France, Monaco : pas de position (TVA française du produit) ; Corse (code postal 20…) :
 *       CORSE
 *   <li>pays de l'Union européenne : CEE (intracommunautaire, autoliquidation à l'achat)
 *   <li>hors UE (DOM compris, hors du territoire TVA de l'UE) : IMPORT pour un fournisseur, IE
 *       pour un client
 * </ul>
 */
public class LvmePositionFiscaleService {

  public static final String CORSE = "CORSE";
  public static final String CEE = "CEE";
  public static final String IMPORT = "IMPORT";
  public static final String EXPORT = "IE";

  /** États membres de l'UE (codes ISO 3166 alpha-2). */
  protected static final Set<String> UE_CODES =
      Set.of(
          "AT", "BE", "BG", "CY", "CZ", "DE", "DK", "EE", "ES", "FI", "GR", "HR", "HU", "IE", "IT",
          "LT", "LU", "LV", "MT", "NL", "PL", "PT", "RO", "SE", "SI", "SK");

  /** Mêmes pays par leur nom (certains pays de la base n'ont pas de code ISO). */
  protected static final Set<String> UE_NOMS =
      Set.of(
          "AUTRICHE", "BELGIQUE", "BULGARIE", "CHYPRE", "TCHEQUIE", "REPUBLIQUE TCHEQUE",
          "ALLEMAGNE", "DANEMARK", "ESTONIE", "ESPAGNE", "FINLANDE", "GRECE", "CROATIE", "HONGRIE",
          "IRLANDE", "ITALIE", "LITUANIE", "LUXEMBOURG", "LETTONIE", "MALTE", "PAYS-BAS",
          "PAYS BAS", "POLOGNE", "PORTUGAL", "ROUMANIE", "SUEDE", "SLOVENIE", "SLOVAQUIE");

  protected static final Set<String> FRANCE_NOMS = Set.of("FRANCE", "MONACO");

  /**
   * Adresse qui porte le pays du tiers : l'adresse par défaut de ses adresses postales (celle
   * qu'Axelor prendra comme adresse principale à l'enregistrement), sinon la première, sinon
   * l'adresse principale. Relue en base si l'écran n'en a que l'id.
   */
  public Address adresse(Partner partner) {
    if (partner == null) {
      return null;
    }
    Address address = null;
    if (partner.getPartnerAddressList() != null) {
      address =
          partner.getPartnerAddressList().stream()
              .filter(pa -> pa.getAddress() != null && Boolean.TRUE.equals(pa.getIsDefaultAddr()))
              .map(PartnerAddress::getAddress)
              .findFirst()
              .orElse(
                  partner.getPartnerAddressList().stream()
                      .map(PartnerAddress::getAddress)
                      .filter(java.util.Objects::nonNull)
                      .findFirst()
                      .orElse(null));
    }
    if (address == null) {
      address = partner.getMainAddress();
    }
    if (address != null && address.getId() != null && address.getCountry() == null) {
      address = JPA.find(Address.class, address.getId());
    }
    return address;
  }

  /** Pays du tiers, ou null s'il n'est pas renseigné. */
  public Country pays(Partner partner) {
    Address address = adresse(partner);
    return address == null ? null : address.getCountry();
  }

  /**
   * Code de la position fiscale déduite du pays : null pour la France / Monaco hors Corse (aucune
   * position), ou si le pays n'est pas renseigné.
   */
  public String codePosition(Partner partner) {
    Country country = pays(partner);
    if (country == null) {
      return null;
    }
    String code = country.getAlpha2Code() == null ? "" : country.getAlpha2Code().trim().toUpperCase();
    String nom = normaliser(country.getName());
    if ("FR".equals(code) || "MC".equals(code) || FRANCE_NOMS.contains(nom)) {
      return estCorse(adresse(partner)) ? CORSE : null;
    }
    if (UE_CODES.contains(code) || UE_NOMS.contains(nom)) {
      return CEE;
    }
    boolean client = Boolean.TRUE.equals(partner.getIsCustomer());
    boolean fournisseur = Boolean.TRUE.equals(partner.getIsSupplier());
    return fournisseur && !client ? IMPORT : EXPORT;
  }

  /** Position fiscale déduite du pays (null : aucune position, TVA du produit). */
  public FiscalPosition position(Partner partner) {
    String code = codePosition(partner);
    if (code == null) {
      return null;
    }
    return JPA.all(FiscalPosition.class).filter("self.code = ?", code).fetchOne();
  }

  protected boolean estCorse(Address address) {
    if (address == null) {
      return false;
    }
    String zip = address.getZip();
    if (zip == null || zip.isBlank()) {
      zip = address.getAddressL6();
    }
    return zip != null && zip.trim().startsWith("20");
  }

  protected String normaliser(String texte) {
    if (texte == null) {
      return "";
    }
    return Normalizer.normalize(texte, Normalizer.Form.NFD)
        .replaceAll("\\p{M}", "")
        .trim()
        .toUpperCase(Locale.ROOT);
  }
}
