import { LightningElement, api } from 'lwc';
import { askInChat, listenForScroll, revealOnScroll } from 'c/viewChatLauncher';

const TYPING_MS = 700;
const BLUE = 'tone-blue';
const GOLD = 'tone-gold';
const RED = 'tone-red';
const INK = 'tone-ink';

// Sample answers only. Nothing here is a real price, quote or account record:
// real figures come from the agent in the live chat.
const SKILLS = [
    {
        id: 'rates',
        title: 'List rates and quotes',
        blurb: 'Rate card prices for CTV and display, and a quote for your budget.',
        icon: 'M3 12h4l3-8 4 16 3-8h4',
        question: 'What is your list rate for Connected TV?',
        answer: 'Connected TV rates',
        rows: [
            { label: 'List CPM', value: 'From the live rate card', tone: BLUE },
            { label: 'Your quote', value: 'Built from budget and dates', tone: INK },
            { label: 'Seller', value: 'Copied on every deal', tone: INK }
        ],
        note: 'The desk reads the live rate card. This page stores no prices.'
    },
    {
        id: 'counter',
        title: 'Counter an offer',
        blurb: 'Name your CPM. The desk accepts it or counters within the rules.',
        icon: 'M7 7h10M7 7l3-3M7 7l3 3M17 17H7M17 17l-3-3M17 17l-3 3',
        question: 'Can you do $30 CPM on a CTV flight?',
        answer: 'Your offer',
        rows: [
            { label: 'You offered', value: '$30 CPM', tone: INK },
            { label: 'Desk response', value: 'Counter within floor rules', tone: GOLD },
            { label: 'Next step', value: 'Accept, revise or ask a seller', tone: INK }
        ],
        note: 'In live chat you get the exact counter and total.'
    },
    {
        id: 'package',
        title: 'Custom packages',
        blurb: 'Bundles across sports, news and more go straight to a seller.',
        icon: 'M4 7l8-4 8 4-8 4-8-4zM4 12l8 4 8-4M4 17l8 4 8-4',
        question: 'Can you build a sports and news package?',
        answer: 'Handed to a seller',
        rows: [
            { label: 'Owner', value: 'Your account seller', tone: INK },
            { label: 'Shared with them', value: 'Your brief and dates', tone: INK },
            { label: 'Status', value: 'Seller notified', tone: BLUE }
        ],
        note: 'Custom work is always priced by a person.'
    },
    {
        id: 'pacing',
        locked: true,
        title: 'Campaign pacing',
        blurb: 'Delivery against plan for your flights. Just name your company.',
        icon: 'M4 20V10M10 20V4M16 20v-7M22 20H2',
        question: 'How is my campaign pacing?',
        answer: 'Your campaigns (sample)',
        rows: [
            { label: 'Spring CTV flight', value: '72% delivered, on pace', tone: BLUE, pct: 72 },
            { label: 'Display retargeting', value: '48% delivered, behind', tone: GOLD, pct: 48 },
            { label: 'Holiday sports', value: 'Starts next week', tone: INK, pct: 3 }
        ],
        note: 'Name your company in the chat and the desk shows that account only.'
    },
    {
        id: 'invoices',
        locked: true,
        title: 'Invoices',
        blurb: 'What is paid, what is due and what is overdue.',
        icon: 'M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6',
        question: 'Show my open invoices',
        answer: 'Your invoices (sample)',
        rows: [
            { label: 'Invoice 1042', value: 'Paid', tone: BLUE },
            { label: 'Invoice 1057', value: 'Due in 12 days', tone: INK },
            { label: 'Invoice 1061', value: 'Overdue by 5 days', tone: RED }
        ],
        note: 'Name your company in the chat and the desk shows that account only.'
    }
];

export default class ViewBuyersAskDesk extends LightningElement {
    @api signInUrl;

    picked = 'rates';
    typing = false;

    get skills() {
        return SKILLS.map((s, i) => {
            const on = s.id === this.picked;
            return {
                ...s,
                locked: !!s.locked,
                pressed: on ? 'true' : 'false',
                cardClass: `card reveal${on ? ' card--on' : ''}`,
                delayStyle: `--vb-delay: ${i * 80}ms`
            };
        });
    }

    get current() {
        return SKILLS.find((s) => s.id === this.picked);
    }

    // One-item list keyed by skill, so the answer card is a new element (and
    // replays its entrance) each time the buyer picks a different card.
    get answers() {
        const c = this.current;
        return [
            {
                key: c.id,
                title: c.answer,
                note: c.note,
                rows: c.rows.map((r) => ({
                    ...r,
                    key: r.label,
                    valueClass: `value ${r.tone}`,
                    hasBar: typeof r.pct === 'number',
                    barClass: `bar-fill ${r.tone}`,
                    barStyle: `width: ${r.pct || 0}%`
                }))
            }
        ];
    }

    get question() {
        return this.current.question;
    }

    get isLocked() {
        return !!this.current.locked;
    }

    get showSignIn() {
        return this.isLocked && !!this.signInUrl;
    }

    get showAnswer() {
        return !this.typing;
    }

    handlePick(event) {
        const id = event.currentTarget.dataset.id;
        if (!id || id === this.picked) {
            return;
        }
        this.picked = id;
        const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
        if (reduce) {
            this.typing = false;
            return;
        }
        this.typing = true;
        clearTimeout(this.typingTimer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.typingTimer = setTimeout(() => {
            this.typing = false;
        }, TYPING_MS);
    }

    handleAsk() {
        askInChat(this.question);
    }

    renderedCallback() {
        if (this.started) {
            return;
        }
        this.started = true;
        this.stopReveal = revealOnScroll(this.template);
        this.stopScroll = listenForScroll('ask', this.template.host);
    }

    disconnectedCallback() {
        clearTimeout(this.typingTimer);
        if (this.stopReveal) {
            this.stopReveal();
        }
        if (this.stopScroll) {
            this.stopScroll();
        }
    }
}
