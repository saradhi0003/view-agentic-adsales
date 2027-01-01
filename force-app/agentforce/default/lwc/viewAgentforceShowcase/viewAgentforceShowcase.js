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

const EMPTY_FEED = new Set(['', 'Unavailable', 'Unknown', 'Not Started', 'not_started', 'unknown']);

export default class ViewAgentforceShowcase extends LightningElement {
    @track persona = 'buyer';
    @track draft = PROMPTS.buyer;
    @track messages = [];
    @track state = {
        accountLabel: 'Holding Company Acura',
        quotes: [],
        handoffs: [],
        pacingPct: null,
        pacingPctLabel: '',
        paceLabel: '',
        paceLabelHuman: '',
        pacingFlights: '',
        pacingSummary: '',
        pacingAggregate: '',
        composerKey: 0,
        forecastQuarter: '2026-Q2',
        forecastState: '',
        forecastStateHuman: '',
        commitAmount: null,
        quotaAmount: null,
        commitLabel: '',
        quotaLabel: '',
        attainmentPct: null,
        attainmentLabel: '',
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

    get quoteRows() {
        if (!this.hasQuotes) {
            return [];
        }
        return this.state.quotes.map((q) => {
            const amountLabel = q.amountLabel || this.formatMoney(q.amount);
            const name = (q.name || '').replace(/\s*\(example\)\s*/i, '').trim();
            return {
                ...q,
                name,
                amountLabel,
                displayLine: [name, q.status, amountLabel].filter(Boolean).join(' · ')
            };
        });
    }

    get refreshedLabel() {
        if (!this.state || !this.state.refreshedAt) {
            return 'Waiting for live state';
        }
        return 'Updated ' + new Date(this.state.refreshedAt).toLocaleTimeString();
    }

    get pacingPctDisplay() {
        if (this.state.pacingPctLabel) {
            return this.state.pacingPctLabel;
        }
        return this.state.pacingPct == null ? '—' : Number(this.state.pacingPct).toFixed(1) + '%';
    }

    get paceLabelDisplay() {
        return this.state.paceLabelHuman || this.humanStatus(this.state.paceLabel) || '—';
    }

    get pacePillClass() {
        const label = (this.state.paceLabel || '').toLowerCase();
        if (label === 'on_track' || label === 'ahead') {
            return 'pill ok';
        }
        if (label === 'behind') {
            return 'pill open';
        }
        return 'pill';
    }

    get pacingFlightsDisplay() {
        return this.state.pacingFlights || 'Waiting for delivery rows…';
    }

    get pacingAggregateDisplay() {
        return this.state.pacingAggregate || this.state.pacingSummary || '';
    }

    get forecastQuarterDisplay() {
        return this.state.forecastQuarter || '2026-Q2';
    }

    get forecastStateDisplay() {
        return this.state.forecastStateHuman || this.humanStatus(this.state.forecastState) || '—';
    }

    get forecastPillClass() {
        const raw = (this.state.forecastState || '').toLowerCase();
        if (raw === 'on track' || raw === 'on_track') {
            return 'pill ok';
        }
        if (raw === 'at risk' || raw === 'at_risk') {
            return 'pill open';
        }
        return 'pill';
    }

    get commitDisplay() {
        return this.state.commitLabel || this.formatMoney(this.state.commitAmount);
    }

    get quotaDisplay() {
        return this.state.quotaLabel || this.formatMoney(this.state.quotaAmount);
    }

    get attainmentDisplay() {
        if (this.state.attainmentLabel) {
            return this.state.attainmentLabel;
        }
        return this.state.attainmentPct == null ? '—' : Number(this.state.attainmentPct).toFixed(1) + '%';
    }

    get cpmOutlookDisplay() {
        return this.state.cpmMarginOutlook || '';
    }

    handlePersonaClick(event) {
        const next = event.currentTarget.dataset.id;
        if (!next || next === this.persona) {
            return;
        }
        this.persona = next;
        this.clearDraft();
        this.messages = [
            ...this.messages,
            {
                id: 'sys-' + Date.now(),
                role: 'system',
                text: 'Switched to ' + (this.personas.find((p) => p.id === next) || {}).label
            }
        ];
        this.scrollChat();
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
        const persona = this.persona;
        this.messages = [
            ...this.messages,
            { id: 'u-' + Date.now(), role: 'user', text, persona }
        ];
        this.clearDraft();
        this.scrollChat();
        this.busy = true;
        this.error = undefined;
        try {
            const result = await sendMessage({ persona, message: text });
            const reply =
                result && result.reply && String(result.reply).trim()
                    ? result.reply
                    : 'No reply came back for that turn. Try the suggested prompt again.';
            this.messages = [
                ...this.messages,
                {
                    id: 'a-' + Date.now(),
                    role: 'agent',
                    text: reply,
                    persona: result.persona || persona,
                    handoffKey: result.handoffKey
                }
            ];
            this.applyState(result.state);
            this.scrollChat();
        } catch (e) {
            this.error = e.body && e.body.message ? e.body.message : e.message || 'Chat failed';
            this.messages = [
                ...this.messages,
                {
                    id: 'a-err-' + Date.now(),
                    role: 'agent',
                    text: 'That turn did not complete. ' + this.error,
                    persona
                }
            ];
            this.scrollChat();
        } finally {
            this.busy = false;
        }
    }

    async handleReset() {
        this.busy = true;
        this.error = undefined;
        try {
            this.applyState(await resetDemo());
            this.messages = [
                {
                    id: 'sys-reset-' + Date.now(),
                    role: 'system',
                    text: 'Showcase reset. Open buyer handoffs for Holding Company Acura were closed.'
                }
            ];
            this.persona = 'buyer';
            this.clearDraft();
        } catch (e) {
            this.error = e.body && e.body.message ? e.body.message : e.message || 'Reset failed';
        } finally {
            this.busy = false;
        }
    }

    async refreshState(silent) {
        try {
            this.applyState(await getLiveState());
            if (!silent) {
                this.error = undefined;
            }
        } catch (e) {
            if (!silent) {
                this.error = e.body && e.body.message ? e.body.message : e.message || 'State refresh failed';
            }
        }
    }

    /**
     * Keep last-good pacing/forecast when a write-turn refresh returns empty/zero placeholders,
     * so the right panel never flashes blank on video.
     */
    applyState(next) {
        if (!next) {
            return;
        }
        const prev = this.state || {};
        const merged = { ...prev, ...next };

        const nextPaceEmpty =
            next.pacingPct == null &&
            EMPTY_FEED.has(next.paceLabelHuman || next.paceLabel || '');
        if (nextPaceEmpty && prev.pacingPct != null) {
            merged.pacingPct = prev.pacingPct;
            merged.pacingPctLabel = prev.pacingPctLabel;
            merged.paceLabel = prev.paceLabel;
            merged.paceLabelHuman = prev.paceLabelHuman;
            merged.pacingFlights = prev.pacingFlights;
            merged.pacingSummary = prev.pacingSummary;
            merged.pacingAggregate = prev.pacingAggregate;
        }

        const nextForecastEmpty =
            (next.commitAmount == null || Number(next.commitAmount) === 0) &&
            (next.quotaAmount == null || Number(next.quotaAmount) === 0) &&
            EMPTY_FEED.has(next.forecastStateHuman || next.forecastState || '');
        if (nextForecastEmpty && prev.commitAmount != null && Number(prev.commitAmount) > 0) {
            merged.commitAmount = prev.commitAmount;
            merged.quotaAmount = prev.quotaAmount;
            merged.commitLabel = prev.commitLabel;
            merged.quotaLabel = prev.quotaLabel;
            merged.attainmentPct = prev.attainmentPct;
            merged.attainmentLabel = prev.attainmentLabel;
            merged.forecastState = prev.forecastState;
            merged.forecastStateHuman = prev.forecastStateHuman;
            merged.cpmMarginOutlook = prev.cpmMarginOutlook;
            merged.forecastSummary = prev.forecastSummary;
            merged.forecastQuarter = prev.forecastQuarter || merged.forecastQuarter;
        }

        if ((!next.quotes || next.quotes.length === 0) && prev.quotes && prev.quotes.length) {
            merged.quotes = prev.quotes;
        }

        this.state = merged;
    }

    humanStatus(raw) {
        if (!raw) {
            return '';
        }
        const key = String(raw).trim().toLowerCase().replace(/\s+/g, '_');
        const map = {
            at_risk: 'At Risk',
            on_track: 'On Track',
            not_started: 'Not Started',
            behind: 'Behind',
            ahead: 'Ahead',
            unknown: 'Unknown'
        };
        return map[key] || raw;
    }

    formatMoney(value) {
        if (value == null || value === '') {
            return '—';
        }
        const num = Number(value);
        if (Number.isNaN(num)) {
            return '—';
        }
        const abs = Math.abs(num);
        const sign = num < 0 ? '-' : '';
        if (abs >= 1000000) {
            return sign + '$' + (abs / 1000000).toFixed(2) + 'M';
        }
        if (abs >= 1000) {
            return sign + '$' + Math.round(abs / 1000) + 'K';
        }
        return sign + '$' + abs.toFixed(2);
    }

    clearDraft() {
        this.draft = '';
        this.composerKey = (this.composerKey || 0) + 1;
        // Force-clear in case the textarea lagged behind the tracked value.
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => {
            const box = this.template.querySelector('textarea');
            if (box) {
                box.value = '';
            }
        }, 0);
    }

    scrollChat() {
        const bump = () => {
            const pane = this.template.querySelector('.messages');
            if (pane) {
                pane.scrollTop = pane.scrollHeight;
            }
        };
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        requestAnimationFrame(() => {
            bump();
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(bump, 0);
        });
    }
}
