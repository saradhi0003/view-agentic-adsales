import { createElement } from 'lwc';
import ViewBuyersHero from 'c/viewBuyersHero';

function mount() {
    const el = createElement('c-view-buyers-hero', { is: ViewBuyersHero });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-hero', () => {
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

    it('renders one h1, the eyebrow and both actions', () => {
        const el = mount();
        const root = el.shadowRoot;
        expect(root.querySelectorAll('h1')).toHaveLength(1);
        expect(root.querySelector('h1').textContent).toContain('inventory in minutes');
        expect(root.querySelector('.eyebrow').textContent).toContain('CTV and display advertising');
        expect(root.querySelector('a.vb-btn--secondary').textContent).toContain('See products');
    });

    it('shows a chat preview with no prices', () => {
        const el = mount();
        const text = el.shadowRoot.querySelector('.preview').textContent;
        expect(text).toContain("What's your CTV rate for 2M impressions?");
        expect(text).not.toMatch(/\$\s?\d/);
    });

    it('opens the chat from Chat with sales', () => {
        const launchChat = mockChat();
        const el = mount();
        el.shadowRoot.querySelector('button.vb-btn--primary').click();
        expect(launchChat).toHaveBeenCalledTimes(1);
    });
});
