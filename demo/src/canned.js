import { FLOOR_CPM, LIST_CPM, listQuote, priceOffer, sellerCounterCpm } from './pricing.js';

export const ACCOUNTS = [
  { id: 'bluepeak-media', name: 'Bluepeak Media', buyer: 'Bluepeak Holdings' },
  { id: 'bluepeak-social', name: 'Bluepeak Social', buyer: 'Bluepeak Holdings' },
  { id: 'brightside', name: 'Brightside Insurance', buyer: 'Brightside Insurance' },
  { id: 'capricorn', name: 'Capricorn Coffee', buyer: 'Capricorn Coffee' },
  { id: 'crestline', name: 'Crestline Bank', buyer: 'Crestline Bank' },
];

export const BUYER_SCOPE = {
  org: 'Bluepeak Holdings',
  type: 'agency',
  allowed: ['Bluepeak Media', 'Bluepeak Social'],
};

export const PRODUCT = {
  code: 'ADS_CTV_Impressions',
  name: 'CTV pre-roll',
  listCpm: LIST_CPM,
  floorCpm: FLOOR_CPM,
};

function moneyLabel(value) {
  return Number(value).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

export function sellerListReply(accountName, quantity) {
  const quote = listQuote(quantity);
  return {
    kind: 'list',
    quote,
    text:
      `For ${accountName}, ${PRODUCT.name} lists at $${moneyLabel(quote.listCpm)} CPM. ` +
      `${Number(quantity).toLocaleString('en-US')} impressions is $${moneyLabel(quote.total)} at list. ` +
      `I can price an offer next. The floor and the 15 percent review line stay in the pricing rules, not in this reply.`,
  };
}

export function sellerOfferReply(accountName, quantity, offerCpm) {
  const result = priceOffer({ quantity, offerCpm });
  const counter = sellerCounterCpm();
  let text;
  if (result.decision === 'reject') {
    text =
      `I cannot book ${accountName} at $${moneyLabel(result.netCpm)} CPM. ` +
      `That offer is below the floor, so the quote is not bookable. I can counter at $${moneyLabel(FLOOR_CPM)} CPM.`;
  } else if (result.decision === 'escalate') {
    text =
      `$${moneyLabel(result.netCpm)} CPM is still at or above the floor, but the discount is ${result.discountPct.toFixed(1)} percent of list. ` +
      `A person has to review that. I will not mark it bookable. A counter at $${moneyLabel(counter)} CPM can clear without that review.`;
  } else {
    text =
      `Accepted for ${accountName} at $${moneyLabel(result.netCpm)} CPM. ` +
      `${Number(quantity).toLocaleString('en-US')} impressions is $${moneyLabel(result.netTotal)}. The line is bookable.`;
  }
  return { kind: 'offer', decision: result.decision, result, counter, text };
}

export function buyerReply({ accountName, quantity, offerCpm }) {
  if (!BUYER_SCOPE.allowed.includes(accountName)) {
    return {
      decision: 'refuse',
      text: `I can only quote for the accounts on your list (${BUYER_SCOPE.allowed.join(', ')}).`,
    };
  }
  if (offerCpm == null || offerCpm === '') {
    const quote = listQuote(quantity);
    return {
      decision: 'list',
      quote,
      text: `For ${accountName}, list is $${moneyLabel(quote.listCpm)} CPM. Total $${moneyLabel(quote.total)}.`,
    };
  }
  const result = priceOffer({ quantity, offerCpm });
  if (result.decision === 'accept') {
    return {
      decision: 'accept',
      result,
      text: `Offer accepted at $${moneyLabel(result.netCpm)} CPM. Total $${moneyLabel(result.netTotal)}.`,
    };
  }
  if (result.decision === 'escalate') {
    return {
      decision: 'escalate',
      result,
      text: `A View seller is reviewing this and will reply here.`,
    };
  }
  return {
    decision: 'reject',
    result,
    text: `I cannot accept $${moneyLabel(result.netCpm)} CPM. I can counter at $${moneyLabel(FLOOR_CPM)} CPM, total $${moneyLabel(FLOOR_CPM * (quantity / 1000))}.`,
  };
}
