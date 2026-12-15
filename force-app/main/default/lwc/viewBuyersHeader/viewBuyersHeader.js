import { LightningElement } from 'lwc';
import { openChat, scrollToSection } from 'c/viewChatLauncher';

export default class ViewBuyersHeader extends LightningElement {
    menuOpen = false;

    links = [
        { section: 'ask', href: '#ask', label: 'Ask the desk' },
        { section: 'products', href: '#products', label: 'Products' },
        { section: 'how', href: '#how', label: 'How it works' },
        { section: 'faq', href: '#faq', label: 'FAQ' }
    ];

    get navClass() {
        return this.menuOpen ? 'nav nav--open' : 'nav';
    }

    get menuExpandedText() {
        return this.menuOpen ? 'true' : 'false';
    }

    get menuLabel() {
        return this.menuOpen ? 'Close menu' : 'Open menu';
    }

    toggleMenu() {
        this.menuOpen = !this.menuOpen;
    }

    handleNav(event) {
        event.preventDefault();
        this.menuOpen = false;
        scrollToSection(event.currentTarget.dataset.section);
    }

    handleHome(event) {
        event.preventDefault();
        this.menuOpen = false;
        window.scrollTo({ top: 0, behavior: 'smooth' });
    }

    handleChat() {
        this.menuOpen = false;
        openChat();
    }
}
