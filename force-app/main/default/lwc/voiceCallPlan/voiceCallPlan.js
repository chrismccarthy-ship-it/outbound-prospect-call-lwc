import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import PLAN from '@salesforce/schema/VoiceCall.Call_Plan__c';
import BEFORE from '@salesforce/schema/VoiceCall.Call_Plan_Created_Before_Call__c';

const SAFE_COLOR = /^[#(),.%\sa-zA-Z0-9-]{3,40}$/;

export default class VoiceCallPlan extends LightningElement {
    @api recordId;
    @api primaryColor;
    @api accentColor;
    @api hideWhenEmpty = false;

    record;
    error;

    @wire(getRecord, { recordId: '$recordId', fields: [PLAN, BEFORE] })
    wiredRecord({ data, error }) {
        if (data) {
            this.record = data;
            this.error = undefined;
        } else if (error) {
            this.record = undefined;
            this.error = error;
        }
    }

    get planText() {
        return this.record ? getFieldValue(this.record, PLAN) : null;
    }

    get hasPlan() {
        return !!(this.planText && this.planText.trim());
    }

    get showEmpty() {
        return !!this.record && !this.hasPlan && !(this.hideWhenEmpty === true || this.hideWhenEmpty === 'true');
    }

    get preparedBefore() {
        return this.record ? getFieldValue(this.record, BEFORE) === true : false;
    }

    get badgeText() {
        return this.preparedBefore ? 'Plan created before the call' : 'Plan created after the call started';
    }

    get badgeIcon() {
        return this.preparedBefore ? 'utility:success' : 'utility:warning';
    }

    get badgeClass() {
        return 'badge ' + (this.preparedBefore ? 'badge-ok' : 'badge-late');
    }

    get rootStyle() {
        const vars = [];
        if (this.primaryColor && SAFE_COLOR.test(this.primaryColor)) {
            vars.push('--lp-a:' + this.primaryColor.trim());
        }
        if (this.accentColor && SAFE_COLOR.test(this.accentColor)) {
            vars.push('--lp-b:' + this.accentColor.trim());
        }
        return vars.join(';');
    }

    // Reads the layout written by the Prospect Call List. Returns null for any other text so the raw text shows.
    get parsed() {
        const text = this.planText;
        if (!text) {
            return null;
        }
        const out = { title: '', headline: '', opener: '', talk: [], avoid: [], next: '' };
        let mode = 'head';
        let n = 0;
        let recognized = false;
        text.split(/\r?\n/).forEach((raw) => {
            const line = raw.trim();
            if (!line) {
                return;
            }
            if (!out.title) {
                out.title = line;
            } else if (/^Open with:/i.test(line)) {
                out.opener = line.replace(/^Open with:\s*/i, '');
                mode = 'opener';
                recognized = true;
            } else if (/^Talk about:?$/i.test(line)) {
                mode = 'talk';
                recognized = true;
            } else if (/^Do not discuss:?$/i.test(line)) {
                mode = 'avoid';
                recognized = true;
            } else if (/^Next step:/i.test(line)) {
                out.next = line.replace(/^Next step:\s*/i, '');
                mode = 'next';
                recognized = true;
            } else if (mode === 'talk' || mode === 'avoid') {
                n += 1;
                out[mode].push({ key: mode + n, text: line.replace(/^[-*]\s*/, '') });
            } else if (mode === 'head') {
                out.headline = out.headline ? out.headline + ' ' + line : line;
            } else if (mode === 'opener') {
                out.opener += ' ' + line;
            } else if (mode === 'next') {
                out.next += ' ' + line;
            }
        });
        return recognized ? out : null;
    }
}
