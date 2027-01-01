import { openChat, scrollToSection, listenForScroll, revealOnScroll, SCROLL_EVENT } from 'c/viewChatLauncher';

describe('c-view-chat-launcher', () => {
    afterEach(() => {
        delete window.embeddedservice_bootstrap;
        jest.restoreAllMocks();
    });

    it('opens Enhanced Chat when the bootstrap is loaded', () => {
        const launchChat = jest.fn(() => Promise.resolve());
        window.embeddedservice_bootstrap = { utilAPI: { launchChat } };
        expect(openChat()).toBe(true);
        expect(launchChat).toHaveBeenCalledTimes(1);
    });

    it('scrolls to the bottom and does nothing else when chat is not loaded', () => {
        const scrollTo = jest.spyOn(window, 'scrollTo').mockImplementation(() => {});
        expect(openChat()).toBe(false);
        expect(scrollTo).toHaveBeenCalledTimes(1);
    });

    it('survives a launchChat that throws', () => {
        jest.spyOn(window, 'scrollTo').mockImplementation(() => {});
        window.embeddedservice_bootstrap = {
            utilAPI: {
                launchChat: () => {
                    throw new Error('not ready');
                }
            }
        };
        expect(() => openChat()).not.toThrow();
    });

    it('routes section scroll requests to the matching listener only', () => {
        const products = { scrollIntoView: jest.fn() };
        const faq = { scrollIntoView: jest.fn() };
        const stopA = listenForScroll('products', products);
        const stopB = listenForScroll('faq', faq);
        scrollToSection('faq');
        expect(faq.scrollIntoView).toHaveBeenCalledTimes(1);
        expect(products.scrollIntoView).not.toHaveBeenCalled();
        stopA();
        stopB();
        window.dispatchEvent(new CustomEvent(SCROLL_EVENT, { detail: { name: 'faq' } }));
        expect(faq.scrollIntoView).toHaveBeenCalledTimes(1);
    });

    it('shows reveal elements at once when IntersectionObserver is missing', () => {
        const root = document.createElement('div');
        for (let i = 0; i < 2; i++) {
            const p = document.createElement('p');
            p.className = 'reveal';
            root.appendChild(p);
        }
        revealOnScroll(root);
        expect(root.querySelectorAll('.reveal.is-visible')).toHaveLength(2);
    });
});
