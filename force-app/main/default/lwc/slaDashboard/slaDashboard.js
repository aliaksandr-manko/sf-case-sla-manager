import { LightningElement, api, wire } from 'lwc';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import getTeamStats from '@salesforce/apex/SlaDashboardController.getTeamStats';
import CASE_NUMBER from '@salesforce/schema/Case.CaseNumber';
import SUBJECT from '@salesforce/schema/Case.Subject';
import PRIORITY from '@salesforce/schema/Case.Priority';
import SLA_STATUS from '@salesforce/schema/Case.SLA_Status__c';
import SLA_DUE from '@salesforce/schema/Case.SLA_Due__c';
import FIRST_RESPONSE from '@salesforce/schema/Case.First_Response_Due__c';
import ESCALATION from '@salesforce/schema/Case.Escalation_Level__c';
import IMPACT from '@salesforce/schema/Case.Customer_Impact__c';

const FIELDS = [
    CASE_NUMBER,
    SUBJECT,
    PRIORITY,
    SLA_STATUS,
    SLA_DUE,
    FIRST_RESPONSE,
    ESCALATION,
    IMPACT
];

export default class SlaDashboard extends LightningElement {
    @api recordId;

    caseNumber;
    subject;
    priority;
    slaStatus;
    impact;
    escalationLevel;
    dueIso;
    firstResponseIso;

    countdownText = '--:--:--';
    countdownCaption = 'Loading the case…';
    breached = false;
    loadError;

    stats;
    statsError;
    statsLoading = false;

    _timer;

    get isRecordView() {
        return Boolean(this.recordId);
    }

    get caseLabel() {
        const parts = [];
        if (this.caseNumber) {
            parts.push(this.caseNumber);
        }
        if (this.subject) {
            parts.push(this.subject);
        }
        return parts.join(' - ');
    }

    get countdownClass() {
        const tone = this.breached ? 'slds-text-color_error' : 'slds-text-color_success';
        return `countdown ${tone}`;
    }

    get escalationLabel() {
        const level = Number(this.escalationLevel);
        if (!level) {
            return 'Not escalated';
        }
        return `Level ${level}`;
    }

    get impactLabel() {
        return this.impact || 'Not set';
    }

    get priorityLabel() {
        return this.priority || 'Not set';
    }

    get statusLabel() {
        return this.slaStatus || 'Not set';
    }

    get dueLabel() {
        return formatWhen(this.dueIso);
    }

    get firstResponseLabel() {
        return formatWhen(this.firstResponseIso);
    }

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredCase({ data, error }) {
        if (data) {
            this.loadError = undefined;
            this.caseNumber = getFieldValue(data, CASE_NUMBER);
            this.subject = getFieldValue(data, SUBJECT);
            this.priority = getFieldValue(data, PRIORITY);
            this.slaStatus = getFieldValue(data, SLA_STATUS);
            this.impact = getFieldValue(data, IMPACT);
            this.escalationLevel = getFieldValue(data, ESCALATION);
            this.dueIso = getFieldValue(data, SLA_DUE);
            this.firstResponseIso = getFieldValue(data, FIRST_RESPONSE);
            this.paintClock();
        } else if (error) {
            this.loadError = readError(error);
        }
    }

    connectedCallback() {
        if (this.recordId) {
            // The countdown has to tick. Cleared in disconnectedCallback.
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            this._timer = setInterval(() => {
                this.paintClock();
            }, 1000);
            return;
        }
        this.loadStats();
    }

    disconnectedCallback() {
        if (this._timer !== undefined) {
            clearInterval(this._timer);
        }
    }

    loadStats() {
        this.statsLoading = true;
        getTeamStats()
            .then((data) => {
                this.stats = data;
                this.statsError = undefined;
            })
            .catch((error) => {
                this.stats = undefined;
                this.statsError = readError(error);
            })
            .finally(() => {
                this.statsLoading = false;
            });
    }

    paintClock() {
        if (!this.dueIso) {
            this.breached = false;
            this.countdownText = '--:--:--';
            this.countdownCaption = this.caseNumber
                ? 'No SLA due date on this case yet.'
                : 'Loading the case…';
            return;
        }

        const dueMs = new Date(this.dueIso).getTime();
        if (Number.isNaN(dueMs)) {
            this.breached = false;
            this.countdownText = '--:--:--';
            this.countdownCaption = 'No SLA due date on this case yet.';
            return;
        }

        const diff = dueMs - Date.now();
        this.breached = diff < 0;
        this.countdownText = formatDuration(Math.abs(diff));
        this.countdownCaption = this.breached
            ? 'Past the SLA due time'
            : 'Time left before the SLA is due';
    }
}

function formatDuration(ms) {
    const total = Math.floor(ms / 1000);
    const hours = Math.floor(total / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    return [hours, minutes, seconds].map((part) => String(part).padStart(2, '0')).join(':');
}

function formatWhen(iso) {
    if (!iso) {
        return 'Not set';
    }
    const date = new Date(iso);
    if (Number.isNaN(date.getTime())) {
        return 'Not set';
    }
    return date.toLocaleString();
}

function readError(error) {
    if (Array.isArray(error?.body)) {
        return error.body
            .map((item) => item.message)
            .filter(Boolean)
            .join(', ');
    }
    if (error?.body?.message) {
        return error.body.message;
    }
    if (error?.message) {
        return error.message;
    }
    return 'Something went wrong loading SLA data.';
}
