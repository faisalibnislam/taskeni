/**
 * Who operates Taskeni (owner, 2026-11-27). One place for the company's name, address and website,
 * used by the site footer, the contact page, the structured data, the web app's Settings footer and every email's footer. The
 * legal pages (src/site/content/legal/*.md), the apps' copyright strings and the operator line in the
 * iOS and Android Settings repeat it by hand.
 */
export const COMPANY = {
  name: "Space Cherries LLC",
  street: "5242 Elbetee Lane",
  city: "Alexandria",
  region: "VA",
  postalCode: "22312",
  country: "USA",
  countryCode: "US",
  website: "https://www.spacecherries.com",
  websiteLabel: "www.spacecherries.com",
} as const;

/** "5242 Elbetee Lane, Alexandria, VA 22312, USA" */
export const COMPANY_ADDRESS = `${COMPANY.street}, ${COMPANY.city}, ${COMPANY.region} ${COMPANY.postalCode}, ${COMPANY.country}`;

/** "© 2026 Space Cherries LLC" */
export const copyright = (year = new Date().getFullYear()) => `© ${year} ${COMPANY.name}`;
