import { createElement } from 'lwc';
import ViewBuyersHowItWorks from 'c/viewBuyersHowItWorks';

function mount() {
    const el = createElement('c-view-buyers-how-it-works', { is: ViewBuyersHowItWorks });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-how-it-works', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        delete window.embeddedservice_bootstrap;
        jest.restoreAllMocks();
    });


    it('renders the four steps in order', () => {
        const el = mount();
        const titles = [...el.shadowRoot.querySelectorAll('ol li h3')].map((h) => h.textContent.replace(/^Step \d: /, ''));
        expect(titles).toEqual(['Ask the desk', 'Get a quote', 'Review terms with a seller', 'Launch your campaign']);
    });
});
