import { test } from 'node:test';
import assert from 'node:assert/strict';
import { FLOOR_CPM, LIST_CPM, listQuote, priceOffer, sellerCounterCpm } from '../src/pricing.js';
import { ACCOUNTS, BUYER_SCOPE, buyerReply, sellerOfferReply } from '../src/canned.js';

test('list quote for 2M CTV impressions is $84,000', () => {
  const quote = listQuote(2_000_000);
  assert.equal(quote.listCpm, LIST_CPM);
  assert.equal(quote.total, 84000);
});

test('guardrail table matches the repo floor and escalation line', () => {
  const cases = [
    [37.8, 'accept'],
    [35.7, 'escalate'],
    [33.6, 'escalate'],
    [33.18, 'reject'],
  ];
  for (const [offer, decision] of cases) {
    const result = priceOffer({ quantity: 2_000_000, offerCpm: offer });
    assert.equal(result.decision, decision, String(offer));
  }
  assert.equal(FLOOR_CPM, 33.6);
});

test('seller counter sits under the 15 percent line', () => {
  assert.equal(sellerCounterCpm(), 36.12);
});

test('seller offer replies expose the pricing decision for the badge', () => {
  assert.equal(sellerOfferReply('Bluepeak Media', 2_000_000, 36).decision, 'accept');
  assert.equal(sellerOfferReply('Bluepeak Media', 2_000_000, 35.7).decision, 'escalate');
  assert.equal(sellerOfferReply('Bluepeak Media', 2_000_000, 33.18).decision, 'reject');
});

test('buyer desk refuses an account outside Bluepeak scope', () => {
  const reply = buyerReply({ accountName: 'Crestline Bank', quantity: 2_000_000 });
  assert.equal(reply.decision, 'refuse');
  assert.match(reply.text, /Bluepeak Media/);
});

test('buyer below-floor offer asks for a seller review path or a floor counter', () => {
  const reply = buyerReply({ accountName: 'Bluepeak Media', quantity: 2_000_000, offerCpm: 20 });
  assert.equal(reply.decision, 'reject');
  assert.match(reply.text, /33\.60/);
});

test('canned copy uses only fictional accounts and no org identifiers', () => {
  const blob = JSON.stringify({ ACCOUNTS, BUYER_SCOPE, reply: sellerOfferReply('Bluepeak Media', 2_000_000, 36) });
  assert.doesNotMatch(blob, /@gmail\.com|00D|orgfarm-|\/home\/|\/Users\//);
  assert.ok(ACCOUNTS.some((account) => account.name === 'Bluepeak Media'));
});
