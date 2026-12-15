import { LightningElement } from 'lwc';
import { listenForScroll, revealOnScroll } from 'c/viewChatLauncher';

const FAQ = [
    {
        key: 'quote',
        question: 'How do I get a quote?',
        answer: 'Open the chat and tell the sales desk the product, volume and flight dates. It prices your request from the current rate card and a seller can review it with you.'
    },
    {
        key: 'person',
        question: 'Can I talk to a person?',
        answer: 'Yes. Ask the desk for a seller at any time and a View seller will reply in the same chat.'
    },
    {
        key: 'inventory',
        question: 'What inventory do you sell?',
        answer: 'Connected TV, display in standard IAB sizes, and packages that combine CTV and display.'
    },
    {
        key: 'minimum',
        question: 'Is there a minimum spend?',
        answer: 'Ask the desk; it depends on product and flight.'
    },
    {
        key: 'data',
        question: 'How is my data used?',
        answer: 'We use what you share in the chat only to answer your request and prepare your quote. Account details are shown only to signed-in buyers for their own account.'
    }
];

export default class ViewBuyersFaq extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    items = FAQ.map((f, i) => ({ ...f, open: false, delayStyle: `--vb-delay: ${i * 80}ms` }));

    connectedCallback() {
        this.stopListening = listenForScroll('faq', this.template.host);
    }

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
        if (this.stopListening) {
            this.stopListening();
        }
    }

    handleToggle(event) {
        // Controlled accordion: state drives the open attribute.
        event.preventDefault();
        const key = event.currentTarget.dataset.key;
        this.items = this.items.map((item) => (item.key === key ? { ...item, open: !item.open } : item));
    }
}
