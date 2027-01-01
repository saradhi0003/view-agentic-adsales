import { ACCOUNTS, BUYER_SCOPE, buyerReply, sellerListReply, sellerOfferReply } from './canned.js';

const state = {
  tab: 'seller',
  sellerAccount: 'Bluepeak Media',
  buyerAccount: 'Bluepeak Media',
  sellerQuantity: 2000000,
  buyerQuantity: 2000000,
  sellerOffer: '36.00',
  buyerOffer: '36.00',
  sellerThread: [],
  buyerThread: [],
  sellerDecision: null,
  buyerDecision: null,
};

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function threadHtml(items) {
  if (!items.length) {
    return '<p class="empty">Ask for a list quote to start. Every number on this page is synthetic example data.</p>';
  }
  return items
    .map(
      (item) =>
        `<div class="msg ${item.role}"><div class="who">${escapeHtml(item.who)}</div>${escapeHtml(item.text)}</div>`,
    )
    .join('');
}

function decisionHtml(decision) {
  if (!decision) return '';
  const label = decision.decision || decision.kind || 'list';
  const hits = decision.result?.hits?.length ? ` · ${decision.result.hits.join(', ')}` : '';
  return `<div class="decision ${escapeHtml(label)}">${escapeHtml(label)}${escapeHtml(hits)}</div>`;
}

function accountOptions(selected) {
  return ACCOUNTS.map(
    (account) =>
      `<option value="${escapeHtml(account.name)}" ${account.name === selected ? 'selected' : ''}>${escapeHtml(account.name)}</option>`,
  ).join('');
}

function render() {
  const root = document.getElementById('app');
  root.innerHTML = `
    <div class="shell">
      <header class="top">
        <div>
          <div class="brand">View · fictional ad sales</div>
          <h1>Agent desk</h1>
        </div>
        <div class="banner">Synthetic data · no keys · canned replies</div>
      </header>
      <nav class="tabs" aria-label="Demo views">
        <button type="button" data-tab="seller" aria-selected="${state.tab === 'seller'}">Seller quote</button>
        <button type="button" data-tab="buyer" aria-selected="${state.tab === 'buyer'}">Buyer desk</button>
        <button type="button" data-tab="architecture" aria-selected="${state.tab === 'architecture'}">Architecture</button>
      </nav>
      ${state.tab === 'architecture' ? architectureView() : deskView()}
    </div>
  `;
  bind();
}

function deskView() {
  const seller = state.tab === 'seller';
  const account = seller ? state.sellerAccount : state.buyerAccount;
  const quantity = seller ? state.sellerQuantity : state.buyerQuantity;
  const offer = seller ? state.sellerOffer : state.buyerOffer;
  const thread = seller ? state.sellerThread : state.buyerThread;
  const decision = seller ? state.sellerDecision : state.buyerDecision;
  return `
    <div class="grid">
      <section class="card">
        <h2>${seller ? 'Seller asks' : 'Buyer desk'}</h2>
        <p>${seller ? 'View Sales Assistant prices from the rate card, then the guardrails decide.' : `${BUYER_SCOPE.org} may quote only ${BUYER_SCOPE.allowed.join(' and ')}.`}</p>
        <label for="account">Account</label>
        <select id="account">${accountOptions(account)}</select>
        <label for="quantity">CTV impressions</label>
        <input id="quantity" type="number" min="1000" step="1000" value="${quantity}" />
        <label for="offer">Offer CPM (optional for a list quote)</label>
        <input id="offer" type="number" min="0" step="0.01" value="${escapeHtml(offer)}" />
        <div class="actions">
          <button type="button" class="primary" id="ask-list">Get list quote</button>
          <button type="button" class="ghost" id="ask-offer">Send offer</button>
        </div>
      </section>
      <section class="card">
        <h2>${seller ? 'Seller conversation' : 'Buyer conversation'}</h2>
        <div class="thread">${threadHtml(thread)}</div>
        ${decisionHtml(decision)}
      </section>
    </div>
  `;
}

function architectureView() {
  return `
    <section class="arch">
      <article>
        <h3>Salesforce CPQ and Revenue Cloud</h3>
        <p>Legacy CPQ holds the catalog slice. Revenue Cloud is the commercial system of record for accounts, quotes, and insertion orders. Money math stays in fixed pricing actions.</p>
      </article>
      <article>
        <h3>Data 360</h3>
        <p>Delivery, invoices, and playbooks are read through Data 360. CRM records stay in the Revenue Cloud org. The agent explains the numbers; it does not invent them.</p>
      </article>
      <article>
        <h3>Agentforce</h3>
        <p>View Buyer Desk talks to buyers. View Sales Assistant is the internal front door and calls pacing, billing, and forecast specialists, then returns one answer.</p>
      </article>
      <article>
        <h3>MCP connector for Claude</h3>
        <p>A remote connector signs the buyer or teammate in and exposes scoped tools. Claude can ask for a quote, but the floor and the 15 percent review line still run in code.</p>
      </article>
    </section>
    <div class="flow">Buyer or Claude → MCP connector → Agentforce → Apex pricing and Data 360 → Revenue Cloud / CPQ. This page is a static walkthrough of that path on fictional accounts such as Bluepeak Media.</div>
  `;
}

function bind() {
  document.querySelectorAll('[data-tab]').forEach((button) => {
    button.addEventListener('click', () => {
      state.tab = button.dataset.tab;
      render();
    });
  });
  const account = document.getElementById('account');
  const quantity = document.getElementById('quantity');
  const offer = document.getElementById('offer');
  if (!account) return;
  account.addEventListener('change', () => {
    if (state.tab === 'seller') state.sellerAccount = account.value;
    else state.buyerAccount = account.value;
  });
  quantity.addEventListener('change', () => {
    if (state.tab === 'seller') state.sellerQuantity = Number(quantity.value);
    else state.buyerQuantity = Number(quantity.value);
  });
  offer.addEventListener('change', () => {
    if (state.tab === 'seller') state.sellerOffer = offer.value;
    else state.buyerOffer = offer.value;
  });
  document.getElementById('ask-list').addEventListener('click', () => runAsk(false));
  document.getElementById('ask-offer').addEventListener('click', () => runAsk(true));
}

function runAsk(withOffer) {
  const quantity = Number(document.getElementById('quantity').value);
  const offer = document.getElementById('offer').value;
  if (state.tab === 'seller') {
    const account = document.getElementById('account').value;
    state.sellerAccount = account;
    state.sellerQuantity = quantity;
    state.sellerOffer = offer;
    if (!withOffer) {
      const reply = sellerListReply(account, quantity);
      state.sellerThread.push({ role: 'user', who: 'Seller', text: `What is the list price for ${quantity.toLocaleString('en-US')} CTV impressions for ${account}?` });
      state.sellerThread.push({ role: 'agent', who: 'View Sales Assistant', text: reply.text });
      state.sellerDecision = { decision: 'list' };
    } else {
      const reply = sellerOfferReply(account, quantity, offer);
      state.sellerThread.push({ role: 'user', who: 'Seller', text: `Offer $${offer} CPM for ${account}.` });
      state.sellerThread.push({ role: 'agent', who: 'View Sales Assistant', text: reply.text });
      state.sellerDecision = reply;
    }
  } else {
    const account = document.getElementById('account').value;
    state.buyerAccount = account;
    state.buyerQuantity = quantity;
    state.buyerOffer = offer;
    const reply = buyerReply({ accountName: account, quantity, offerCpm: withOffer ? offer : null });
    const prompt = withOffer
      ? `I offer $${offer} CPM for ${quantity.toLocaleString('en-US')} CTV impressions for ${account}.`
      : `What is the list price for ${quantity.toLocaleString('en-US')} CTV impressions for ${account}?`;
    state.buyerThread.push({ role: 'user', who: BUYER_SCOPE.org, text: prompt });
    state.buyerThread.push({ role: 'agent', who: 'View Buyer Desk', text: reply.text });
    state.buyerDecision = reply;
  }
  render();
}

render();
