import { LightningElement } from 'lwc';
import { revealOnScroll } from 'c/viewChatLauncher';

export default class ViewBuyersTrust extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    tiles = [
        { key: 'speed', label: 'Answers in seconds', isSpeed: true, delayStyle: '--vb-delay: 0ms' },
        { key: 'person', label: 'Human seller on every deal', isPerson: true, delayStyle: '--vb-delay: 120ms' },
        { key: 'pricing', label: 'Transparent list pricing', delayStyle: '--vb-delay: 240ms' }
    ];

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
    }
}
