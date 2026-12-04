# Data Vault solution

- The raw vault only grows, and every new structure is one macro call:
  - two hubs (partner customer, partner order);
  - two links (order placed by a customer at a store, order line);
  - three satellites, with the partner's personal data in its own satellite.
- Nothing existing changes.
- Identity resolution is a business rule, so it lives in the business vault: `sal_customer`
  is a same-as link from a partner customer to the member with the same normalized phone,
  rebuilt every run.
- The partner sends SKUs, not product ids. The SKU stays in the satellite as delivered, and
  the information mart resolves it to the product.
- The information mart gets the same two tables as the Kimball star. Its `dim_channel` had
  the same latent bug as Kimball's (keys by alphabetical order); keys now follow load order.
