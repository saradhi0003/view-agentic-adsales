import { LightningElement } from 'lwc';
import { openChat, scrollToSection, revealOnScroll } from 'c/viewChatLauncher';

export default class ViewBuyersFooter extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    links = [
        { section: 'products', href: '#products', label: 'Products' },
        { section: 'how', href: '#how', label: 'How it works' },
        { section: 'faq', href: '#faq', label: 'FAQ' }
    ];

    handleNav(event) {
        event.preventDefault();
        scrollToSection(event.currentTarget.dataset.section);
    }

    handleChat() {
        openChat();
    }

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
    }
}
