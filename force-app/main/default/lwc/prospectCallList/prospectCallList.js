import { LightningElement, api } from 'lwc';
import getProspects from '@salesforce/apex/ProspectCallListController.getProspects';
import createCallPlan from '@salesforce/apex/ProspectCallListController.createCallPlan';
import generateNotes from '@salesforce/apex/ProspectCallListController.generateNotes';
import saveCallPlanToVoiceCall from '@salesforce/apex/ProspectCallListController.saveCallPlanToVoiceCall';
import TITLE_BADGE from '@salesforce/resourceUrl/ProspectCallListBadge';

// The voice call record appears only once the softphone connects, so retry for a while.
const SAVE_RETRY_MS = 5000;
const SAVE_MAX_TRIES = 24;
const digits = (s) => String(s || '').replace(/\D/g, '').slice(-10);

// id is the name used by the hide and rename settings in App Builder.
const COLUMNS = [
    { id: 'score', key: 'score', label: 'Priority score', sortable: true },
    { id: 'prospect', key: 'company', label: 'Prospect', sortable: true },
    { id: 'lastContact', key: 'daysSinceContact', label: 'Last contact', sortable: true },
    { id: 'csat', key: 'csat', label: 'CSAT', sortable: true },
    { id: 'nps', key: 'nps', label: 'NPS', sortable: true },
    { id: 'interactions', key: 'interactionCount', label: 'Interactions', sortable: true },
    { id: 'owned', key: 'ownedCount', label: 'Owns', sortable: true },
    { id: 'interest', key: 'interestCount', label: 'Interested in', sortable: true },
    { id: 'fit', key: 'fitSort', label: 'Product fit potential', sortable: true },
    { id: 'notes', key: 'meetingNotes', label: 'Latest meeting notes', sortable: true },
    { id: 'call', key: 'call', label: 'Call', sortable: false }
];

const DEFAULT_HEADING = 'Prospects to call';
const DEFAULT_SUBHEADING = 'High priority prospects stay pinned to the top. Sort any column. Hover a metric for an Agentforce explanation.';
const SAFE_COLOR = /^[#(),.%\sa-zA-Z0-9-]{3,40}$/;

const TIP_WIDTH = 300;

export default class ProspectCallList extends LightningElement {
    // Lightning App Builder settings.
    @api heading;
    @api subheading;
    @api hideSubheading = false;
    @api logoUrl;
    @api logoAlt;
    @api primaryColor;
    @api accentColor;
    @api highPriorityColor;
    @api columnLabels;
    @api headerStartColor;
    @api headerEndColor;
    @api plainHeaders = false;
    @api prospectsJson;
    @api industry;
    @api hideScore = false;
    @api hideProspect = false;
    @api hideLastContact = false;
    @api hideCsat = false;
    @api hideNps = false;
    @api hideInteractions = false;
    @api hideOwned = false;
    @api hideInterest = false;
    @api hideFit = false;
    @api productFitOverrides;
    @api hideNotes = false;
    @api hideCall = false;

    loadedJson;
    loadedIndustry;
    loadedFit;
    prospects = [];
    loading = true;
    error;

    sortKey = 'score';
    sortDir = 'desc';
    selectedId;

    plan;
    planBusy = false;
    notesById = {};
    notesBusy = false;

    tipData;
    tipPos = { left: 0, top: 0 };

    // Per prospect: plans created, calls placed and where the plan was saved.
    plansById = {};
    callsById = {};
    saveById = {};
    timers = {};

    connectedCallback() {
        this.load();
    }

    disconnectedCallback() {
        Object.values(this.timers).forEach((t) => clearTimeout(t));
        this.timers = {};
    }

    renderedCallback() {
        // Move keyboard focus into the warning dialog when it opens.
        if (this.warn && !this.warnFocused) {
            this.warnFocused = true;
            this.template.querySelector('.modal-primary')?.focus();
        }
        // Reload when the custom data setting changes in App Builder.
        if (
            this.loadedJson !== undefined &&
            ((this.prospectsJson || '') !== this.loadedJson || this.industryValue !== this.loadedIndustry)
        ) {
            this.load();
        } else if (this.loadedFit !== undefined && (this.productFitOverrides || '') !== this.loadedFit) {
            // Only the product fit text changed, so re-label the rows without calling the server again.
            this.loadedFit = this.productFitOverrides || '';
            this.prospects = this.prospects.map((p) => this.decorate(p));
        }
    }

    load() {
        this.loadedJson = this.prospectsJson || '';
        this.loadedIndustry = this.industryValue;
        this.loadedFit = this.productFitOverrides || '';
        this.loading = true;
        this.error = undefined;
        this.plan = undefined;
        this.plansById = {};
        this.callsById = {};
        this.saveById = {};
        this.notesById = {};
        getProspects({ customJson: this.loadedJson || null, industry: this.loadedIndustry })
            .then((data) => {
                this.prospects = data.map((p) => this.decorate(p));
                this.selectedId = this.sortedRows[0]?.id;
                this.loadNotes(this.selectedId);
            })
            .catch((e) => {
                this.prospects = [];
                this.error = e?.body?.message || e?.message || 'Could not load prospects.';
            })
            .finally(() => {
                this.loading = false;
            });
    }

    // ---------- configuration ----------

    get industryValue() {
        const v = (this.industry || '').trim();
        return v && v !== 'Default' ? v : null;
    }

    titleBadgeUrl = TITLE_BADGE;

    get headingText() {
        return this.heading && this.heading.trim() ? this.heading : DEFAULT_HEADING;
    }

    get subheadingText() {
        if (this.hideSubheading === true || this.hideSubheading === 'true') {
            return '';
        }
        return this.subheading && this.subheading.trim() ? this.subheading : DEFAULT_SUBHEADING;
    }

    get logoAltText() {
        return this.logoAlt || '';
    }

    get rootStyle() {
        const vars = [];
        const add = (name, value) => {
            if (value && SAFE_COLOR.test(value)) {
                vars.push(name + ':' + value.trim());
            }
        };
        add('--lp-a', this.primaryColor);
        add('--lp-b', this.accentColor);
        add('--hi', this.highPriorityColor);
        add('--hd-a', this.headerStartColor);
        add('--hd-b', this.headerEndColor);
        return vars.join(';');
    }

    get rootClass() {
        return this.plainHeaders === true || this.plainHeaders === 'true' ? 'root plain-headers' : 'root';
    }

    get show() {
        const off = (v) => v === true || v === 'true';
        return {
            score: !off(this.hideScore),
            prospect: !off(this.hideProspect),
            lastContact: !off(this.hideLastContact),
            csat: !off(this.hideCsat),
            nps: !off(this.hideNps),
            interactions: !off(this.hideInteractions),
            owned: !off(this.hideOwned),
            interest: !off(this.hideInterest),
            fit: !off(this.hideFit),
            notes: !off(this.hideNotes),
            call: !off(this.hideCall)
        };
    }

    // "score=Priority, csat=Satisfaction" style overrides keyed by column id
    get labelOverrides() {
        const out = {};
        (this.columnLabels || '').split(/[,;\n]/).forEach((pair) => {
            const i = pair.indexOf('=');
            if (i > 0) {
                const id = pair.slice(0, i).trim();
                const text = pair.slice(i + 1).trim();
                if (id && text) {
                    out[id] = text;
                }
            }
        });
        return out;
    }

    // "Roth IRA" values keyed by prospect id, contact name or company: "Lauren Bailey=Roth IRA, I01-02=CD"
    get fitOverrides() {
        const out = {};
        (this.productFitOverrides || '').split(/[,;\n]/).forEach((pair) => {
            const i = pair.indexOf('=');
            if (i > 0) {
                const key = pair.slice(0, i).trim().toLowerCase();
                const text = pair.slice(i + 1).trim();
                if (key && text) {
                    out[key] = text;
                }
            }
        });
        return out;
    }

    // ---------- data ----------

    // Agentforce likelihood for the suggested product, with the reasons behind it.
    fitDetails(p, fit) {
        const score = fit && p.fitScores ? p.fitScores[fit] : undefined;
        const pct = Number.isInteger(score) ? score : null;
        const reasons = [];
        if (pct !== null) {
            const base = p.fitBase ? p.fitBase[fit] : undefined;
            if (Number.isInteger(base)) {
                reasons.push(
                    'Historical attach rate for ' + fit + (p.industry ? ' in ' + p.industry : '') + ': ' + base + '%'
                );
            }
            (p.fitFactors || []).forEach((f) => reasons.push(f));
            if ((p.productsInterested || []).includes(fit)) {
                reasons.push('Has already asked about it: +12');
            }
        }
        return {
            fitPct: pct,
            fitSort: pct === null ? -1 : pct,
            fitPctText: pct === null ? 'No estimate' : pct + '% likely',
            fitPctClass: 'fit-pct ' + (pct === null ? 'fit-lo' : pct >= 50 ? 'fit-hi' : pct >= 30 ? 'fit-mid' : 'fit-lo'),
            fitReasons: reasons.map((text, i) => ({ key: 'r' + i, text }))
        };
    }

    decorate(p) {
        const overrides = this.fitOverrides;
        const fit =
            overrides[String(p.id || '').toLowerCase()] ||
            overrides[String(p.contactName || '').toLowerCase()] ||
            overrides[String(p.company || '').toLowerCase()] ||
            p.productFit ||
            (p.productsInterested.find((x) => !p.productsOwned.includes(x)) || '');
        return {
            ...p,
            fitText: fit || 'Not set',
            hasFit: !!fit,
            ...this.fitDetails(p, fit),
            sizeText: p.employees > 0 ? p.employees + ' employees' : p.industry || 'Individual',
            interactionCount: p.interactions.length,
            ownedCount: p.productsOwned.length,
            interestCount: p.productsInterested.length,
            noneOwned: p.productsOwned.length === 0,
            noneInterested: p.productsInterested.length === 0,
            ownedText: p.productsOwned.length ? p.productsOwned.join(', ') : 'None',
            interestText: p.productsInterested.length ? p.productsInterested.join(', ') : 'None',
            csatText: p.csat.toFixed(1) + ' / 5',
            csatClass: 'val ' + (p.csat >= 4 ? 'val-good' : p.csat >= 3.5 ? 'val-ok' : 'val-bad'),
            npsClass: 'val ' + (p.nps >= 9 ? 'val-good' : p.nps >= 7 ? 'val-ok' : 'val-bad'),
            pillClass: 'pill pill-' + p.priority.toLowerCase(),
            barStyle: 'width:' + p.score + '%'
        };
    }

    get sortedRows() {
        const dir = this.sortDir === 'asc' ? 1 : -1;
        const key = this.sortKey;
        const val = (r) => {
            const v = r[key];
            return typeof v === 'string' ? v.toLowerCase() : v;
        };
        const rows = [...this.prospects].sort((a, b) => {
            // High priority is always pinned above the rest, then the chosen column decides.
            const pin = Number(b.priority === 'High') - Number(a.priority === 'High');
            if (pin) {
                return pin;
            }
            const x = val(a);
            const y = val(b);
            const c = x < y ? -1 : x > y ? 1 : 0;
            return c ? c * dir : b.score - a.score;
        });
        return rows;
    }

    get rows() {
        return this.sortedRows.map((p) => ({
            ...p,
            rowClass: 'row row-' + p.priority.toLowerCase() + (p.id === this.selectedId ? ' row-selected' : '')
        }));
    }

    get selected() {
        return this.prospects.find((p) => p.id === this.selectedId);
    }

    get highCount() {
        return this.prospects.filter((p) => p.priority === 'High').length;
    }

    get averageScore() {
        if (!this.prospects.length) {
            return 0;
        }
        return Math.round(this.prospects.reduce((s, p) => s + p.score, 0) / this.prospects.length);
    }

    get columns() {
        const show = this.show;
        const labels = this.labelOverrides;
        return COLUMNS.filter((c) => show[c.id]).map((c) => {
            const active = c.key === this.sortKey;
            return {
                ...c,
                label: labels[c.id] || c.label,
                ariaSort: !c.sortable ? null : active ? (this.sortDir === 'asc' ? 'ascending' : 'descending') : 'none',
                arrow: active ? (this.sortDir === 'asc' ? '▲' : '▼') : '↕',
                thClass: active ? 'th th-active' : 'th'
            };
        });
    }

    // ---------- interaction ----------

    handleSort(event) {
        const key = event.currentTarget.dataset.key;
        if (key === this.sortKey) {
            this.sortDir = this.sortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.sortKey = key;
            // Numbers read best biggest first, names read best A to Z.
            this.sortDir = key === 'company' || key === 'meetingNotes' ? 'asc' : 'desc';
        }
    }

    handleSelect(event) {
        const id = event.currentTarget.dataset.id;
        if (id !== this.selectedId) {
            this.selectedId = id;
            this.plan = this.plansById[id];
            this.loadNotes(id);
            // Keep the detail panel, which now sits under the table, in view.
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            requestAnimationFrame(() => this.template.querySelector('.detail')?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }));
        }
    }

    async loadNotes(id) {
        if (!id || this.notesById[id] !== undefined) {
            return;
        }
        this.notesBusy = true;
        try {
            const text = await generateNotes({ prospectId: id, customJson: this.loadedJson || null, industry: this.loadedIndustry });
            this.notesById = { ...this.notesById, [id]: text };
        } catch (e) {
            this.notesById = { ...this.notesById, [id]: null };
        } finally {
            this.notesBusy = false;
        }
    }

    get notesText() {
        const generated = this.notesById[this.selectedId];
        return generated || this.selected?.meetingNotes;
    }

    get notesLabel() {
        const generated = this.notesById[this.selectedId];
        return generated && generated !== this.selected?.meetingNotes ? 'Meeting notes by Agentforce' : 'Meeting notes (stored summary)';
    }

    get planLabel() {
        return this.plan?.source === 'Agentforce' ? 'Agentforce call plan' : 'Call plan (rules-based, Agentforce unavailable)';
    }

    async handleCreatePlan() {
        if (!this.selectedId) {
            return;
        }
        const id = this.selectedId;
        this.planBusy = true;
        this.plan = undefined;
        try {
            const plan = await createCallPlan({ prospectId: id, customJson: this.loadedJson || null, industry: this.loadedIndustry });
            this.plansById = { ...this.plansById, [id]: plan };
            if (this.selectedId === id) {
                this.plan = plan;
            }
            // A call may already be under way: put the new plan on its voice call.
            if (this.callsById[id]) {
                this.startSaving(id);
            }
        } catch (e) {
            this.error = e?.body?.message || e?.message || 'Could not create the call plan.';
        } finally {
            this.planBusy = false;
        }
    }

    // ---------- warn when calling without a plan ----------

    warn;
    pendingButton;
    warnFocused = false;

    handleBeforeCall(event) {
        const p = this.prospects.find((x) => digits(x.phone) === digits(event.detail?.phone));
        if (!p || this.plansById[p.id]) {
            return;
        }
        event.preventDefault();
        this.pendingButton = event.target;
        this.warnFocused = false;
        this.warn = { id: p.id, company: p.company, contactName: p.contactName, step: 1, topics: p.sensitiveTopics ? p.sensitiveTopics.length : 0 };
    }

    get warnTitle() {
        return this.warn?.step === 2 ? 'Are you sure you want to call without a plan?' : 'No call plan yet';
    }

    get warnStepTwo() {
        return this.warn?.step === 2;
    }

    get warnTopicsText() {
        const n = this.warn?.topics || 0;
        return n
            ? n + (n === 1 ? ' sensitive topic is' : ' sensitive topics are') + ' flagged for this prospect, and the plan lists what to avoid saying.'
            : 'The plan lists what to avoid saying so a sensitive topic does not come up by accident.';
    }

    stopClick(event) {
        event.stopPropagation();
    }

    handleWarnKey(event) {
        if (event.key === 'Escape') {
            this.handleWarnCancel();
        }
    }

    handleWarnCancel() {
        this.warn = undefined;
        this.pendingButton = undefined;
    }

    handleWarnCreate() {
        const id = this.warn?.id;
        this.warn = undefined;
        this.pendingButton = undefined;
        if (!id) {
            return;
        }
        // Show that prospect's detail panel, then build the plan there.
        if (id !== this.selectedId) {
            this.selectedId = id;
            this.plan = undefined;
            this.loadNotes(id);
        }
        this.handleCreatePlan();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        requestAnimationFrame(() => this.template.querySelector('.detail')?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }));
    }

    handleWarnCallAnyway() {
        // First click asks again and explains what the rep gives up; the second click places the call.
        if (this.warn && this.warn.step === 1) {
            this.warn = { ...this.warn, step: 2 };
            this.warnFocused = false;
            return;
        }
        const button = this.pendingButton;
        this.warn = undefined;
        this.pendingButton = undefined;
        if (button) {
            button.callAnyway();
        }
    }

    // ---------- save the plan to the voice call record ----------

    handleCallPlaced(event) {
        const phone = event.detail?.phone;
        const p = this.prospects.find((x) => digits(x.phone) === digits(phone));
        if (!p) {
            return;
        }
        this.callsById = { ...this.callsById, [p.id]: { phone, at: Date.now(), planFirst: !!this.plansById[p.id] } };
        if (this.plansById[p.id]) {
            this.startSaving(p.id);
        } else {
            this.setSave(p.id, { state: 'noplan' });
        }
    }

    handleSaveToCall() {
        const id = this.selectedId;
        const p = this.selected;
        if (id && !this.callsById[id] && p) {
            // Rep placed the call outside this list: look for a recent call to this number.
            this.callsById = { ...this.callsById, [id]: { phone: p.phone, at: Date.now(), planFirst: false } };
        }
        this.startSaving(id);
    }

    setSave(id, value) {
        this.saveById = { ...this.saveById, [id]: value };
    }

    startSaving(id) {
        clearTimeout(this.timers[id]);
        this.trySave(id, 0);
    }

    async trySave(id, attempt) {
        const call = this.callsById[id];
        const plan = this.plansById[id];
        const p = this.prospects.find((x) => x.id === id);
        if (!call || !plan || !p) {
            return;
        }
        this.setSave(id, { state: 'saving' });
        let message;
        try {
            const r = await saveCallPlanToVoiceCall({ phone: call.phone, planText: this.planToText(p, plan), planCreatedBeforeCall: !!call.planFirst });
            if (r.saved) {
                this.setSave(id, { state: 'saved', name: r.voiceCallName, url: '/lightning/r/VoiceCall/' + r.voiceCallId + '/view' });
                return;
            }
            message = r.message;
        } catch (e) {
            message = e?.body?.message || e?.message;
        }
        if (attempt + 1 >= SAVE_MAX_TRIES) {
            this.setSave(id, { state: 'failed', message });
            return;
        }
        this.setSave(id, { state: 'waiting' });
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.timers[id] = setTimeout(() => this.trySave(id, attempt + 1), SAVE_RETRY_MS);
    }

    planToText(p, plan) {
        const bullets = (list) => (list || []).map((t) => '- ' + t).join('\n');
        return [
            'Call plan for ' + p.contactName + ', ' + p.company + ' (' + (plan.source === 'Agentforce' ? 'written by Agentforce' : 'rules-based') + ')',
            '',
            plan.headline,
            '',
            'Open with: ' + plan.opener,
            '',
            'Talk about:',
            bullets(plan.talkAbout),
            '',
            'Do not discuss:',
            bullets(plan.avoid),
            '',
            'Next step: ' + plan.nextStep
        ].join('\n');
    }

    get saveInfo() {
        const s = this.saveById[this.selectedId];
        const hasCall = !!this.callsById[this.selectedId];
        if (!this.plan) {
            return null;
        }
        switch (s?.state) {
            case 'saved':
                return { text: 'Saved to voice call ', linkText: s.name, url: s.url, cls: 'save-ok' };
            case 'saving':
                return { text: 'Saving the plan to the voice call...' };
            case 'waiting':
                return { text: 'Waiting for the voice call record to be created, then the plan is saved to it automatically.' };
            case 'failed':
                return { text: 'Not saved. ' + (s.message || ''), retry: true, cls: 'save-warn' };
            default:
                return { text: hasCall ? '' : 'Place the call from this list and the plan is saved to the voice call record.', retry: true };
        }
    }

    // ---------- Agentforce tooltips ----------

    showTip(event) {
        const el = event.currentTarget;
        const p = this.prospects.find((x) => x.id === el.dataset.id);
        if (!p) {
            return;
        }
        const root = this.template.querySelector('.root').getBoundingClientRect();
        const r = el.getBoundingClientRect();
        const left = Math.max(8, Math.min(r.left - root.left + r.width / 2 - TIP_WIDTH / 2, root.width - TIP_WIDTH - 8));
        this.tipPos = { left, top: r.bottom - root.top + 8 };
        this.tipData = this.explain(el.dataset.metric, p);
    }

    hideTip() {
        this.tipData = undefined;
    }

    handleKeydown(event) {
        if (event.key === 'Escape') {
            this.hideTip();
        }
    }

    get tip() {
        if (!this.tipData) {
            return null;
        }
        return { ...this.tipData, style: 'left:' + this.tipPos.left + 'px;top:' + this.tipPos.top + 'px;width:' + TIP_WIDTH + 'px' };
    }

    explain(metric, p) {
        const first = p.contactName.split(' ')[0];
        switch (metric) {
            case 'score':
                return {
                    company: p.company,
                    title: 'Priority score',
                    value: p.score + ' (' + p.priority + ')',
                    what: 'A weighted 0 to 100 score: CSAT 20, NPS 20, buying interest 25, engagement 20, recency 15. 70 and above is High, 50 to 69 is Medium.',
                    means: 'Earned ' + p.csatPoints + ' for CSAT, ' + p.npsPoints + ' for NPS, ' + p.interestPoints + ' for interest, '
                        + p.engagementPoints + ' for engagement and ' + p.recencyPoints + ' for recency. '
                        + (p.priority === 'High'
                            ? 'Strong across the board, so call this prospect first.'
                            : p.priority === 'Medium'
                                ? 'Worth a call this week, but check the weakest component before dialing.'
                                : 'Low odds right now. Nurture with email before spending call time.')
                };
            case 'recency':
                return {
                    company: p.company,
                    title: 'Last contact',
                    value: p.daysSinceContact + ' days ago',
                    what: 'Days since the last logged call, email, meeting or case with this contact.',
                    means: p.daysSinceContact <= 7
                        ? first + ' is warm. Pick up where the last conversation ended and do not repeat the same ask.'
                        : p.daysSinceContact <= 30
                            ? 'Momentum is cooling. Reference the last conversation early to re-establish context.'
                            : 'The relationship has gone quiet. Lead with something new and relevant, not a status check.'
                };
            case 'csat':
                return {
                    company: p.company,
                    title: 'CSAT',
                    value: p.csatText,
                    what: 'Customer satisfaction on a 1 to 5 scale, averaged from recent post-interaction surveys.',
                    means: p.csat >= 4
                        ? first + ' is happy with the service. This is a good moment to expand into new products.'
                        : p.csat >= 3.5
                            ? 'Satisfaction is acceptable but not strong. Confirm things are working before pitching more.'
                            : 'Satisfaction is low. Acknowledge the service experience first and hold the upsell.'
                };
            case 'nps':
                return {
                    company: p.company,
                    title: 'NPS',
                    value: String(p.nps),
                    what: 'Net Promoter answer, 0 to 10: how likely they are to recommend ADP. 9 to 10 are promoters, 7 to 8 are passive, 0 to 6 are detractors.',
                    means: p.nps >= 9
                        ? first + ' is a promoter. Ask for a referral or reference once the main topic is done.'
                        : p.nps >= 7
                            ? 'Passive. Satisfied but not loyal, so a concrete outcome will do more than a pitch.'
                            : 'Detractor risk. Do not ask for referrals or reviews. Focus on fixing what is wrong.'
                };
            case 'interactions':
                return {
                    company: p.company,
                    title: 'Interactions',
                    value: String(p.interactionCount),
                    what: 'Logged touches: calls, emails, meetings, cases and webinars. It measures how engaged the account is.',
                    means: p.interactionCount >= 4
                        ? 'Plenty of history. Read the timeline so you do not ask questions they have already answered.'
                        : 'Limited history. Use this call to discover priorities and decision makers.'
                };
            case 'owned':
                return {
                    company: p.company,
                    title: 'Products owned',
                    value: p.ownedText,
                    what: 'Products this customer already has with you.',
                    means: p.noneOwned
                        ? 'New logo. Position the entry product and a clear first win.'
                        : 'Never pitch what they own. Use it as the anchor for cross-sell: ' + p.productsOwned[0] + ' pairs naturally with their interest areas.'
                };
            case 'interest':
                return {
                    company: p.company,
                    title: 'Interested in',
                    value: p.interestText,
                    what: 'Products they have viewed, asked about or discussed in recent touches.',
                    means: p.noneInterested
                        ? 'No buying signals yet. Ask open questions and listen for a trigger.'
                        : 'Lead with ' + p.productsInterested[0] + '. Interest you can name is the strongest reason this call is worth making.'
                };
            case 'fit':
                return {
                    company: p.company,
                    title: 'Product fit potential',
                    value: p.fitText + (p.fitPct === null ? '' : ', ' + p.fitPct + '% likely'),
                    what: 'A product they do not have yet that could be relevant. The percentage is an Agentforce estimate of how likely they are to take it, from customer factors and the historical purchasing pattern for this product in the industry. It is an illustrative score, not a trained model. Admins can change the product in Lightning App Builder.',
                    means: p.fitReasons.length
                        ? 'Behind the number: ' + p.fitReasons.map((r) => r.text).join('. ') + '.'
                        : 'No estimate for this product. Pick one from the industry catalog in App Builder, or add a productFit to the data.'
                };
            case 'notes':
                return {
                    company: p.company,
                    title: 'Meeting notes',
                    value: 'Agentforce summary',
                    what: 'A summary of previous meetings and calls, written by Agentforce from the logged activity.',
                    means: 'Read it before dialing. It captures commitments made, concerns raised and who decides, so the call picks up where you left off.'
                };
            default:
                return null;
        }
    }
}
