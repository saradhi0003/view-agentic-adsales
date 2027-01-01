import { createElement } from 'lwc';
import ViewBuyersAskDesk from 'c/viewBuyersAskDesk';

function mount(props = {}) {
    const el = createElement('c-view-buyers-ask-desk', { is: ViewBuyersAskDesk });
    Object.assign(el, props);
    document.body.appendChild(el);
    return el;
}

const flush = () => Promise.resolve();

describe('c-view-buyers-ask-desk', () => {
    beforeEach(() => {
        window.matchMedia = jest.fn(() => ({ matches: true })); // reduced motion: no typing delay
    });
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        delete window.embeddedservice_bootstrap;
        jest.useRealTimers();
        jest.restoreAllMocks();
    });

    it('renders five skill cards with the rates card selected', () => {
        const el = mount();
        const cards = el.shadowRoot.querySelectorAll('button.card');
        expect(cards.length).toBe(5);
        expect(cards[0].getAttribute('aria-pressed')).toBe('true');
        expect(el.shadowRoot.querySelector('.msg--buyer').textContent).toBe('What is your list rate for Connected TV?');
        expect(el.shadowRoot.querySelectorAll('.badge').length).toBe(2);
    });

    it('never shows a real price: only the buyer offer of $30 appears', () => {
        const el = mount();
        const text = el.shadowRoot.textContent;
        expect(text).not.toMatch(/\$(?!30 CPM)\d/);
        expect(text).not.toMatch(/33\.60|84,000|67,200/);
    });

    it('switches the sample answer and shows the lock note for pacing', async () => {
        const el = mount();
        el.shadowRoot.querySelector('button[data-id="pacing"]').click();
        await flush();
        expect(el.shadowRoot.querySelector('.answer-title').textContent).toBe('Your campaigns (sample)');
        expect(el.shadowRoot.querySelectorAll('.bar').length).toBe(3);
        expect(el.shadowRoot.querySelector('.lock')).not.toBeNull();
        expect(el.shadowRoot.querySelector('a.vb-btn--secondary')).toBeNull();
    });

    it('shows Sign in only when a sign-in link is configured', async () => {
        const el = mount({ signInUrl: '/viewbuyers/login' });
        el.shadowRoot.querySelector('button[data-id="invoices"]').click();
        await flush();
        expect(el.shadowRoot.querySelector('a.vb-btn--secondary').getAttribute('href')).toBe('/viewbuyers/login');
    });

    it('shows typing dots before the answer when motion is allowed', async () => {
        window.matchMedia = jest.fn(() => ({ matches: false }));
        jest.useFakeTimers();
        const el = mount();
        el.shadowRoot.querySelector('button[data-id="counter"]').click();
        await flush();
        expect(el.shadowRoot.querySelector('.typing')).not.toBeNull();
        expect(el.shadowRoot.querySelector('.msg--desk')).toBeNull();
        jest.advanceTimersByTime(800);
        await flush();
        expect(el.shadowRoot.querySelector('.typing')).toBeNull();
        expect(el.shadowRoot.querySelector('.answer-title').textContent).toBe('Your offer');
    });

    it('opens the chat and sends the question after the agent joins', async () => {
        const launchChat = jest.fn(() => Promise.resolve());
        const sendTextMessage = jest.fn(() => Promise.resolve());
        window.embeddedservice_bootstrap = { utilAPI: { launchChat, sendTextMessage } };
        const el = mount();
        el.shadowRoot.querySelector('.ask-btn').click();
        expect(launchChat).toHaveBeenCalled();
        expect(sendTextMessage).not.toHaveBeenCalled();
        window.dispatchEvent(new CustomEvent('onEmbeddedMessagingFirstBotMessageSent'));
        expect(sendTextMessage).toHaveBeenCalledWith('What is your list rate for Connected TV?');
        window.dispatchEvent(new CustomEvent('onEmbeddedMessagingFirstBotMessageSent'));
        expect(sendTextMessage).toHaveBeenCalledTimes(1);
    });

    it('sends after the fallback wait if the agent event never comes', () => {
        jest.useFakeTimers();
        const sendTextMessage = jest.fn(() => Promise.resolve());
        window.embeddedservice_bootstrap = { utilAPI: { launchChat: jest.fn(() => Promise.resolve()), sendTextMessage } };
        const el = mount();
        el.shadowRoot.querySelector('.ask-btn').click();
        jest.advanceTimersByTime(6000);
        expect(sendTextMessage).toHaveBeenCalledTimes(1);
    });

    it('just opens the chat when sendTextMessage is not available', () => {
        const launchChat = jest.fn(() => Promise.resolve());
        window.embeddedservice_bootstrap = { utilAPI: { launchChat } };
        const el = mount();
        el.shadowRoot.querySelector('.ask-btn').click();
        expect(launchChat).toHaveBeenCalled();
    });

    it('scrolls to the chat area when no chat is loaded', () => {
        window.scrollTo = jest.fn();
        const el = mount();
        el.shadowRoot.querySelector('.ask-btn').click();
        expect(window.scrollTo).toHaveBeenCalled();
    });
});
