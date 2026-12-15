import { LightningElement } from 'lwc';
import { openChat, listenForScroll, revealOnScroll } from 'c/viewChatLauncher';

const PRODUCTS = [
    {
        key: 'ctv',
        title: 'Connected TV',
        description: 'Premium streaming inventory on the big screen, bought at household level.',
        bullets: ['Premium streaming apps', 'Household targeting', 'Full-screen, non-skippable spots']
    },
    {
        key: 'display',
        title: 'Display',
        description: 'Standard IAB sizes across web and app, placed next to relevant content.',
        bullets: ['Standard IAB sizes', 'Contextual targeting', 'Web and in-app placements']
    },
    {
        key: 'package',
        title: 'Package deals',
        description: 'CTV plus display bundles that reach the same audience on every screen.',
        bullets: ['CTV plus display bundles', 'One plan, one flight', 'A seller reviews every package']
    }
];

export default class ViewBuyersProducts extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    products = PRODUCTS.map((p, i) => ({
        ...p,
        delayStyle: `--vb-delay: ${i * 120}ms`,
        isCtv: p.key === 'ctv',
        isDisplay: p.key === 'display',
        askLabel: `Ask about rates for ${p.title}`
    }));

    connectedCallback() {
        this.stopListening = listenForScroll('products', this.template.host);
    }

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
        if (this.stopListening) {
            this.stopListening();
        }
    }

    handleAsk() {
        openChat();
    }
}
