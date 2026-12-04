import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import resolve from '@salesforce/apex/OutboundCallTargetController.resolve';

const MODE_THIS = 'This record';

export default class OutboundCallButton extends LightningElement {
    // Supplied by the record page, absent on Home and App pages.
    @api recordId;

    // Lightning App Builder properties.
    @api mode = MODE_THIS;
    @api buttonLabel = 'Call';
    @api variant = 'brand';
    @api showTarget = false;
    @api lookupField;
    @api targetRecordId;
    @api phoneNumber;
    @api targetName;
    @api phoneField;

    busy = false;
    target;
    errorText;

    dialValue;
    dialRecordId;
    renderedDialValue;
    pendingDial = false;
    loadedKey;

    get inputKey() {
        return [
            this.recordId, this.mode, this.lookupField, this.targetRecordId,
            this.phoneNumber, this.targetName, this.phoneField
        ].join('|');
    }

    get buttonClass() {
        const outline = this.variant === 'brand-outline' || this.variant === 'neutral';
        const kind = this.variant === 'destructive' ? 'lp-danger' : outline ? 'lp-outline' : 'lp-filled';
        return 'lp-btn ' + kind;
    }

    get showSubtitle() {
        return this.showTarget === true || this.showTarget === 'true' || !!this.warning;
    }

    get warning() {
        if (this.errorText) {
            return this.errorText;
        }
        return this.target && !this.target.phone ? this.target.message : null;
    }

    get subtitle() {
        if (this.warning) {
            return this.warning;
        }
        if (!this.target) {
            return '';
        }
        return [this.target.name, this.target.displayPhone].filter(Boolean).join(' · ');
    }

    get subtitleClass() {
        return this.warning ? 'subtitle subtitle-warn' : 'subtitle';
    }

    renderedCallback() {
        // Re-resolve when App Builder properties or the page record change.
        if (this.inputKey !== this.loadedKey) {
            this.loadedKey = this.inputKey;
            this.refresh();
        }
        this.renderedDialValue = this.dialValue;
        if (this.pendingDial && this.dialValue) {
            this.pendingDial = false;
            this.dial();
        }
    }

    async lookup() {
        try {
            this.errorText = null;
            const result = await resolve({
                recordId: this.recordId || null,
                mode: this.mode,
                lookupField: this.lookupField,
                targetRecordId: this.targetRecordId,
                phoneNumber: this.phoneNumber,
                targetName: this.targetName,
                phoneField: this.phoneField
            });
            this.target = result;
            this.dialValue = result.phone || undefined;
            // Tie the call to the page record (e.g. the Case) when there is one, otherwise to the target.
            this.dialRecordId = this.recordId || result.targetId || undefined;
            return result;
        } catch (e) {
            this.target = undefined;
            this.errorText = e?.body?.message || e?.message || 'Could not look up the number to call.';
            return null;
        }
    }

    async refresh() {
        await this.lookup();
    }

    handleClick() {
        // A parent can cancel this event to stop the call, for example to show a warning first.
        const proceed = this.dispatchEvent(new CustomEvent('beforecall', {
            detail: { phone: this.phoneNumber, name: this.targetName },
            cancelable: true
        }));
        if (proceed) {
            this.placeCall();
        }
    }

    /** Places the call without raising beforecall again. Used after a parent has shown its warning. */
    @api
    callAnyway() {
        return this.placeCall();
    }

    async placeCall() {
        this.busy = true;
        // Always resolve fresh so a changed phone number is never dialed from stale data.
        const result = await this.lookup();
        this.busy = false;
        if (!result || !result.phone) {
            this.toast('Cannot place call', result?.message || this.errorText, 'warning');
            return;
        }
        if (this.renderedDialValue === result.phone) {
            this.dial();
        } else {
            // The hidden dialer must render the new number before its click() is called.
            this.pendingDial = true;
        }
    }

    dial() {
        const dialer = this.refs.dialer;
        if (!dialer) {
            return;
        }
        dialer.click();
        // Lets a parent (for example the Prospect Call List) react once the call has been placed.
        this.dispatchEvent(new CustomEvent('callplaced', {
            detail: { phone: this.dialValue, name: this.target?.name, targetId: this.dialRecordId }
        }));
        const who = [this.target?.name, this.target?.displayPhone].filter(Boolean).join(' · ');
        this.toast('Dialing', who || this.dialValue, 'success');
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
