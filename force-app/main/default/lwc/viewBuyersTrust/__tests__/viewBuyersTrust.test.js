import { createElement } from 'lwc';
import ViewBuyersTrust from 'c/viewBuyersTrust';

function mount() {
    const el = createElement('c-view-buyers-trust', { is: ViewBuyersTrust });
    document.body.appendChild(el);
    return el;
}

describe('c-view-buyers-trust', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        delete window.embeddedservice_bootstrap;
        jest.restoreAllMocks();
    });


    it('renders three word-only tiles', () => {
        const el = mount();
        const labels = [...el.shadowRoot.querySelectorAll('.label')].map((l) => l.textContent);
        expect(labels).toEqual(['Answers in seconds', 'Human seller on every deal', 'Transparent list pricing']);
        expect(el.shadowRoot.textContent).not.toMatch(/\d/);
    });
});
