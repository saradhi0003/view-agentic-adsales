import { createElement } from 'lwc';
import ViewBuyersFaq from 'c/viewBuyersFaq';

function mount() {
    const el = createElement('c-view-buyers-faq', { is: ViewBuyersFaq });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-faq', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        delete window.embeddedservice_bootstrap;
        jest.restoreAllMocks();
    });


    it('renders five questions, all closed', () => {
        const el = mount();
        const items = el.shadowRoot.querySelectorAll('details');
        expect(items).toHaveLength(5);
        items.forEach((d) => expect(d.open).toBe(false));
        expect(el.shadowRoot.textContent).toContain('Ask the desk; it depends on product and flight.');
    });

    it('opens and closes a question when its summary is clicked', async () => {
        const el = mount();
        const summary = el.shadowRoot.querySelectorAll('summary')[3];
        summary.click();
        await Promise.resolve();
        let details = el.shadowRoot.querySelectorAll('details')[3];
        expect(details.open).toBe(true);
        expect(el.shadowRoot.querySelectorAll('details')[0].open).toBe(false);
        el.shadowRoot.querySelectorAll('summary')[3].click();
        await Promise.resolve();
        details = el.shadowRoot.querySelectorAll('details')[3];
        expect(details.open).toBe(false);
    });
});
