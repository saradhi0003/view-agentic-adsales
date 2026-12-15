/**
 * Shared helpers for the View Buyers site.
 *
 * openChat(): opens the Enhanced Chat window that the Embedded Messaging
 * component on the page has already loaded. It never loads the bootstrap
 * script itself and never prices anything: quotes come only from the chat.
 *
 * scrollToSection(name): section ids inside shadow DOM can't be reached by
 * a #hash link, so sections listen for this event and scroll themselves.
 */
export const SCROLL_EVENT = 'vbscrolltosection';

function scrollToBottom() {
    try {
        const doc = document.scrollingElement || document.documentElement;
        window.scrollTo({ top: doc.scrollHeight, behavior: 'smooth' });
    } catch (e) {
        // Nothing else to do: the chat button stays where the page put it.
    }
}

export function openChat() {
    try {
        const util = window.embeddedservice_bootstrap?.utilAPI;
        if (util && typeof util.launchChat === 'function') {
            const result = util.launchChat();
            if (result && typeof result.catch === 'function') {
                result.catch(() => scrollToBottom());
            }
            return true;
        }
    } catch (e) {
        // Fall through to the no-chat path below.
    }
    scrollToBottom();
    return false;
}

export const FIRST_BOT_EVENT = 'onEmbeddedMessagingFirstBotMessageSent';
export const SEND_FALLBACK_MS = 6000;

/**
 * askInChat(text): opens the chat, then sends text as the buyer's first
 * message once the agent has joined (its first message), or after a short
 * fallback wait if the chat was already open. If sendTextMessage is not
 * available (Enhanced Chat v1), the chat just opens and the buyer types.
 * Returns true when the chat could be opened.
 */
export function askInChat(text) {
    const util = window.embeddedservice_bootstrap?.utilAPI;
    if (!util || typeof util.launchChat !== 'function') {
        scrollToBottom();
        return false;
    }
    if (typeof util.sendTextMessage !== 'function' || !text) {
        return openChat();
    }
    let sent = false;
    let timer;
    const send = () => {
        if (sent) {
            return;
        }
        sent = true;
        window.removeEventListener(FIRST_BOT_EVENT, send);
        clearTimeout(timer);
        try {
            const r = util.sendTextMessage(text);
            if (r && typeof r.catch === 'function') {
                r.catch(() => {});
            }
        } catch (e) {
            // The chat is open; the buyer can type the question.
        }
    };
    window.addEventListener(FIRST_BOT_EVENT, send);
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    timer = setTimeout(send, SEND_FALLBACK_MS);
    try {
        const result = util.launchChat();
        if (result && typeof result.catch === 'function') {
            result.catch(() => {
                sent = true;
                window.removeEventListener(FIRST_BOT_EVENT, send);
                clearTimeout(timer);
                scrollToBottom();
            });
        }
    } catch (e) {
        sent = true;
        window.removeEventListener(FIRST_BOT_EVENT, send);
        clearTimeout(timer);
        scrollToBottom();
        return false;
    }
    return true;
}

export function scrollToSection(name) {
    try {
        window.dispatchEvent(new CustomEvent(SCROLL_EVENT, { detail: { name } }));
    } catch (e) {
        // Ignore: scrolling is a convenience only.
    }
}

/**
 * Lets a section component scroll itself into view when asked.
 * Returns a function that removes the listener.
 */
export function listenForScroll(name, host) {
    const handler = (event) => {
        if (event?.detail?.name !== name || !host) {
            return;
        }
        const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
        host.scrollIntoView({ behavior: reduce ? 'auto' : 'smooth', block: 'start' });
    };
    window.addEventListener(SCROLL_EVENT, handler);
    return () => window.removeEventListener(SCROLL_EVENT, handler);
}

/**
 * Fades and slides in every .reveal element inside a component when it
 * scrolls into view. Without IntersectionObserver, or when the user prefers
 * reduced motion, everything is shown at once. Returns a cleanup function.
 */
export function revealOnScroll(root) {
    const els = root ? Array.from(root.querySelectorAll('.reveal')) : [];
    const show = (el) => el.classList.add('is-visible');
    const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    if (!els.length) {
        return () => {};
    }
    if (reduce || typeof window.IntersectionObserver !== 'function') {
        els.forEach(show);
        return () => {};
    }
    const io = new window.IntersectionObserver(
        (entries) => {
            entries.forEach((entry) => {
                if (entry.isIntersecting) {
                    show(entry.target);
                    io.unobserve(entry.target);
                }
            });
        },
        { threshold: 0.12, rootMargin: '0px 0px -40px 0px' }
    );
    els.forEach((el) => io.observe(el));
    return () => io.disconnect();
}
