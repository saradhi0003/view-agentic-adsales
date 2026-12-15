import { LightningElement } from 'lwc';
import { openChat, scrollToSection, revealOnScroll } from 'c/viewChatLauncher';

export default class ViewBuyersHero extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    handleChat() {
        openChat();
    }

    handleProducts(event) {
        event.preventDefault();
        scrollToSection('products');
    }

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
    }
}
