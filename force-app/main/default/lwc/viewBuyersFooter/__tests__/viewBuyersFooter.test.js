import { createElement } from 'lwc';
import ViewBuyersFooter from 'c/viewBuyersFooter';

function mount() {
    const el = createElement('c-view-buyers-footer', { is: ViewBuyersFooter });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-footer', () => {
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

    it('renders three columns and the copyright line, with no contact details', () => {
        const el = mount();
        const root = el.shadowRoot;
        expect(root.querySelectorAll('.col')).toHaveLength(3);
        expect(root.querySelector('.bottom').textContent).toContain('2026 View Ad Sales');
        expect(root.textContent).not.toMatch(/@|\+?\d{3}[\s-]\d{3}/);
    });

    it('opens the chat from Talk to sales', () => {
        const launchChat = mockChat();
        const el = mount();
        el.shadowRoot.querySelector('button.vb-btn--primary').click();
        expect(launchChat).toHaveBeenCalledTimes(1);
    });
});
