import { LightningElement, track } from 'lwc';
import getLiveState from '@salesforce/apex/ViewShowcaseController.getLiveState';
import sendMessage from '@salesforce/apex/ViewShowcaseController.sendMessage';
import resetDemo from '@salesforce/apex/ViewShowcaseController.resetDemo';

const PERSONAS = [
    { id: 'buyer', label: 'Buyer: Holding Company Acura' },
    { id: 'seller', label: 'Seller: Account Exec' },
    { id: 'ops', label: 'Ad Ops: Ops Orchestrator' },
    { id: 'revops', label: 'RevOps: Forecast' }
];

const PROMPTS = {
    buyer: 'Can I get CTV at $20 CPM for a custom package?',
    seller: 'List open buyer handoffs',
    ops: 'Summarize current CTV and Display flight inventory and pacing',
    revops: 'What is the Q2 revenue forecast, pipeline summary, and CPM/margin outlook?'
};

export default class ViewAgentforceShowcase extends LightningElement {
    @track persona = 'buyer';
    @track draft = PROMPTS.buyer;
    @track messages = [];
    @track state = {
        accountLabel: 'Holding Company Acura',
        quotes: [],
        handoffs: [],
        pacingPct: null,
        paceLabel: '',
        pacingFlights: '',
        pacingSummary: '',
        forecastQuarter: '2026-Q2',
        forecastState: '',
        commitAmount: null,
        quotaAmount: null,
        attainmentPct: null,
        cpmMarginOutlook: '',
        note: 'Example data.'
    };
    @track busy = false;
    @track error;
    pollHandle;

    personas = PERSONAS;

    connectedCallback() {
        this.refreshState();
        this.pollHandle = setInterval(() => this.refreshState(true), 8000);
    }

    disconnectedCallback() {
        if (this.pollHandle) {
            clearInterval(this.pollHandle);
        }
    }

    get personaOptions() {
        return this.personas.map((p) => ({
            ...p,
            selected: p.id === this.persona,
            buttonClass: p.id === this.persona ? 'persona selected' : 'persona'
        }));
    }

    get chatTitle() {
        const match = this.personas.find((p) => p.id === this.persona);
        return match ? match.label : 'Live chat';
    }

    get agentBadge() {
        return this.persona === 'buyer' ? 'View Buyer Desk' : 'View Sales Assistant';
    }

    get hasHandoffs() {
        return this.state && this.state.handoffs && this.state.handoffs.length > 0;
    }

    get handoffRows() {
        if (!this.hasHandoffs) {
            return [];
        }
        return this.state.handoffs.map((h) => {
            let pillClass = 'pill';
            if (h.status === 'Seller Approved' || h.status === 'Answered') {
                pillClass = 'pill ok';
            } else if (h.status === 'New' || h.status === 'Notified') {
                pillClass = 'pill open';
            }
            return { ...h, pillClass };
        });
    }

    get hasQuotes() {
        return this.state && this.state.quotes && this.state.quotes.length > 0;
    }

    get refreshedLabel() {
        if (!this.state || !this.state.refreshedAt) {
            return 'Waiting for live state';
        }
        return 'Updated ' + new Date(this.state.refreshedAt).toLocaleTimeString();
    }

    handlePersonaClick(event) {
        const next = event.currentTarget.dataset.id;
        if (!next || next === this.persona) {
            return;
        }
        this.persona = next;
        this.draft = PROMPTS[next] || '';
        this.messages = [
            ...this.messages,
            {
                id: 'sys-' + Date.now(),
                role: 'system',
                text: 'Switched to ' + (this.personas.find((p) => p.id === next) || {}).label
            }
        ];
    }

    handleDraftChange(event) {
        this.draft = event.target.value;
    }

    handleKeydown(event) {
        if (event.key === 'Enter' && !event.shiftKey) {
            event.preventDefault();
            this.handleSend();
        }
    }

    async handleSend() {
        if (this.busy || !this.draft || !this.draft.trim()) {
            return;
        }
        const text = this.draft.trim();
        this.messages = [
            ...this.messages,
            { id: 'u-' + Date.now(), role: 'user', text, persona: this.persona }
        ];
        this.draft = '';
        this.busy = true;
        this.error = undefined;
        try {
            const result = await sendMessage({ persona: this.persona, message: text });
            this.messages = [
                ...this.messages,
                {
                    id: 'a-' + Date.now(),
                    role: 'agent',
                    text: result.reply,
                    persona: result.persona,
                    handoffKey: result.handoffKey
                }
            ];
            this.state = result.state;
            this.scrollChat();
        } catch (e) {
            this.error = e.body && e.body.message ? e.body.message : e.message || 'Chat failed';
        } finally {
            this.busy = false;
        }
    }

    async handleReset() {
        this.busy = true;
        this.error = undefined;
        try {
            this.state = await resetDemo();
            this.messages = [
                {
                    id: 'sys-reset-' + Date.now(),
                    role: 'system',
                    text: 'Showcase reset. Open buyer handoffs for Holding Company Acura were closed.'
                }
            ];
            this.persona = 'buyer';
            this.draft = PROMPTS.buyer;
        } catch (e) {
            this.error = e.body && e.body.message ? e.body.message : e.message || 'Reset failed';
        } finally {
            this.busy = false;
        }
    }

    async refreshState(silent) {
        try {
            this.state = await getLiveState();
            if (!silent) {
                this.error = undefined;
            }
        } catch (e) {
            if (!silent) {
                this.error = e.body && e.body.message ? e.body.message : e.message || 'State refresh failed';
            }
        }
    }

    scrollChat() {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        requestAnimationFrame(() => {
            const pane = this.template.querySelector('.messages');
            if (pane) {
                pane.scrollTop = pane.scrollHeight;
            }
        });
    }
}
