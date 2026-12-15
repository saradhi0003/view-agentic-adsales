import { createElement } from 'lwc';
import ViewBuyersHeader from 'c/viewBuyersHeader';

function mount() {
    const el = createElement('c-view-buyers-header', { is: ViewBuyersHeader });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-header', () => {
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

    it('renders the brand, three section links and the quote button', () => {
        const el = mount();
        const root = el.shadowRoot;
        expect(root.querySelector('header')).not.toBeNull();
        expect(root.querySelector('.wordmark').textContent).toBe('View Ad Sales');
        const links = [...root.querySelectorAll('nav a')].map((a) => a.textContent);
        expect(links).toEqual(['Ask the desk', 'Products', 'How it works', 'FAQ']);
        expect(root.querySelector('button.quote').textContent).toContain('Get a quote');
    });

    it('opens the chat from Get a quote', () => {
        const launchChat = mockChat();
        const el = mount();
        el.shadowRoot.querySelector('button.quote').click();
        expect(launchChat).toHaveBeenCalledTimes(1);
    });

    it('toggles the mobile menu and its aria state', async () => {
        const el = mount();
        const menu = el.shadowRoot.querySelector('button.menu');
        expect(menu.getAttribute('aria-expanded')).toBe('false');
        menu.click();
        await Promise.resolve();
        expect(menu.getAttribute('aria-expanded')).toBe('true');
        expect(menu.getAttribute('aria-label')).toBe('Close menu');
        expect(el.shadowRoot.querySelector('nav').className).toContain('nav--open');
    });

    it('asks the matching section to scroll when a link is clicked', () => {
        const heard = jest.fn();
        window.addEventListener('vbscrolltosection', heard);
        const el = mount();
        el.shadowRoot.querySelector('a[data-section="faq"]').click();
        expect(heard.mock.calls[0][0].detail.name).toBe('faq');
        window.removeEventListener('vbscrolltosection', heard);
    });
});
