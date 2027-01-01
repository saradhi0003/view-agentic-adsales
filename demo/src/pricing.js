/** Rules-first pricing. Same floor and 15 percent escalation line as the MCP guardrails. */

export const LIST_CPM = 42;
export const FLOOR_CPM = 33.6;
export const ESCALATE_DISCOUNT_PCT = 15;
export const AUTO_ACCEPT_DISCOUNT_PCT = 14;

export function money(value) {
  return Math.round((Number(value) + Number.EPSILON) * 100) / 100;
}

export function discountPct(listPrice, proposed) {
  const listCents = Math.round(Number(listPrice) * 100);
  const proposedCents = Math.round(Number(proposed) * 100);
  if (!listCents) return 0;
  return ((listCents - proposedCents) / listCents) * 100;
}

export function priceOffer({ listCpm = LIST_CPM, floorCpm = FLOOR_CPM, quantity, offerCpm }) {
  const qty = Number(quantity);
  const offer = Number(offerCpm);
  if (!(qty > 0) || !(offer >= 0) || !(listCpm >= 0)) {
    return {
      decision: 'reject',
      hits: ['invalid_input'],
      bookable: false,
      humanRequired: false,
      netCpm: 0,
      netTotal: 0,
      discountPct: 0,
    };
  }
  const netCpm = money(offer);
  const netTotal = money(netCpm * (qty / 1000));
  const discount = discountPct(listCpm, netCpm);
  if (netCpm < floorCpm) {
    return {
      decision: 'reject',
      hits: ['below_floor'],
      bookable: false,
      humanRequired: false,
      netCpm,
      netTotal,
      discountPct: discount,
    };
  }
  if (discount >= ESCALATE_DISCOUNT_PCT) {
    return {
      decision: 'escalate',
      hits: ['discount_threshold'],
      bookable: false,
      humanRequired: true,
      netCpm,
      netTotal,
      discountPct: discount,
    };
  }
  return {
    decision: 'accept',
    hits: [],
    bookable: true,
    humanRequired: false,
    netCpm,
    netTotal,
    discountPct: discount,
  };
}

export function listQuote(quantity, listCpm = LIST_CPM) {
  const qty = Number(quantity);
  return {
    listCpm,
    floorCpm: FLOOR_CPM,
    quantity: qty,
    total: money(listCpm * (qty / 1000)),
  };
}

export function sellerCounterCpm(listCpm = LIST_CPM, floorCpm = FLOOR_CPM) {
  const target = money(listCpm * (1 - AUTO_ACCEPT_DISCOUNT_PCT / 100));
  return target < floorCpm ? money(floorCpm) : target;
}
