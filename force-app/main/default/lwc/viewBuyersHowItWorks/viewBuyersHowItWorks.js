import { LightningElement } from 'lwc';
import { listenForScroll, revealOnScroll } from 'c/viewChatLauncher';

const STEPS = [
    { n: 1, title: 'Ask the desk', text: 'Tell the AI sales desk what you want to run, when and for whom.' },
    { n: 2, title: 'Get a quote', text: 'The desk prices your request from the current rate card.' },
    { n: 3, title: 'Review terms with a seller', text: 'A View seller checks the details and answers anything custom.' },
    { n: 4, title: 'Launch your campaign', text: 'Approve the plan and your campaign goes live.' }
    ];

export default class ViewBuyersHowItWorks extends LightningElement {
    renderedCallback() {
        if (this.revealStarted) {
            return;
        }
        this.revealStarted = true;
        this.stopReveal = revealOnScroll(this.template);
    }

    steps = STEPS.map((s, i) => ({ ...s, delayStyle: `--vb-delay: ${200 + i * 160}ms` }));


    connectedCallback() {
        this.stopListening = listenForScroll('how', this.template.host);
    }

    disconnectedCallback() {
        if (this.stopReveal) {
            this.stopReveal();
        }
        if (this.stopListening) {
            this.stopListening();
        }
    }
}
