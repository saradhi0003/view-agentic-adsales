import { createElement } from 'lwc';
import ViewBuyersProducts from 'c/viewBuyersProducts';

function mount() {
    const el = createElement('c-view-buyers-products', { is: ViewBuyersProducts });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-products', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        delete window.embeddedservice_bootstrap;
        jest.restoreAllMocks();
    });

    function mockChat() {
        const launchChat = jest.fn(() => Promise.resolve());
        window.embeddedservice_bootstrap = { utilAPI: { launchChat } };
        return launchChat;
    }

    it('renders three product cards with three bullets each and no prices', () => {
        const el = mount();
        const cards = el.shadowRoot.querySelectorAll('li.card');
        expect(cards).toHaveLength(3);
        expect([...cards].map((c) => c.querySelector('h3').textContent)).toEqual(['Connected TV', 'Display', 'Package deals']);
        cards.forEach((c) => expect(c.querySelectorAll('.bullets li')).toHaveLength(3));
        expect(el.shadowRoot.textContent).not.toMatch(/\$\s?\d/);
    });

    it('opens the chat from Ask about rates', () => {
        const launchChat = mockChat();
        const el = mount();
        el.shadowRoot.querySelectorAll('button.ask')[1].click();
        expect(launchChat).toHaveBeenCalledTimes(1);
    });

    it('scrolls itself into view when asked', () => {
        const el = mount();
        el.scrollIntoView = jest.fn();
        window.dispatchEvent(new CustomEvent('vbscrolltosection', { detail: { name: 'products' } }));
        expect(el.scrollIntoView).toHaveBeenCalled();
    });
});
