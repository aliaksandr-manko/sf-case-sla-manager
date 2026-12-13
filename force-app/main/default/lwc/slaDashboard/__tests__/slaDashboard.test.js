import { createElement } from 'lwc';
import SlaDashboard from 'c/slaDashboard';
import { getRecord } from 'lightning/uiRecordApi';
import getTeamStats from '@salesforce/apex/SlaDashboardController.getTeamStats';

jest.mock(
    '@salesforce/apex/SlaDashboardController.getTeamStats',
    () => ({
        default: jest.fn()
    }),
    { virtual: true }
);

const NOW = new Date('2026-06-15T12:00:00.000Z').getTime();
const CASE_ID = '500000000000001AAA';

function caseRecord(overrides) {
    const fields = {
        CaseNumber: { value: '00001234' },
        Subject: { value: 'Ventilator alarm' },
        Priority: { value: 'High' },
        SLA_Status__c: { value: 'On Track' },
        Customer_Impact__c: { value: 'Critical' },
        Escalation_Level__c: { value: 0 },
        SLA_Due__c: { value: '2026-06-15T13:30:00.000Z' },
        First_Response_Due__c: { value: '2026-06-15T13:00:00.000Z' },
        ...overrides
    };
    return {
        apiName: 'Case',
        id: CASE_ID,
        fields
    };
}

function mount(recordId) {
    const element = createElement('c-sla-dashboard', { is: SlaDashboard });
    if (recordId) {
        element.recordId = recordId;
    }
    document.body.appendChild(element);
    return element;
}

function text(element, id) {
    return element.shadowRoot.querySelector(`[data-id="${id}"]`).textContent;
}

function flush() {
    // Macrotask so promise callbacks and the LWC render both finish first.
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    return new Promise((resolve) => setTimeout(resolve, 0));
}

describe('c-sla-dashboard', () => {
    beforeEach(() => {
        jest.spyOn(Date, 'now').mockReturnValue(NOW);
        getTeamStats.mockReset();
    });

    afterEach(() => {
        jest.restoreAllMocks();
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows the time left on a case', async () => {
        const element = mount(CASE_ID);
        getRecord.emit(caseRecord());
        await flush();

        expect(text(element, 'case-label')).toBe('00001234 - Ventilator alarm');
        expect(text(element, 'countdown')).toBe('01:30:00');
        expect(text(element, 'caption')).toBe('Time left before the SLA is due');
        expect(element.shadowRoot.querySelector('[data-id="countdown"]').className).toContain(
            'slds-text-color_success'
        );
        expect(text(element, 'priority')).toBe('High');
        expect(text(element, 'status')).toBe('On Track');
        expect(text(element, 'impact')).toBe('Critical');
        expect(text(element, 'escalation')).toBe('Not escalated');
        expect(getTeamStats).not.toHaveBeenCalled();
    });

    it('shows a breach once the due time has passed', async () => {
        const element = mount(CASE_ID);
        getRecord.emit(
            caseRecord({
                CaseNumber: { value: '00001235' },
                Subject: { value: 'Pump stopped' },
                Priority: { value: 'Medium' },
                SLA_Status__c: { value: 'Breached' },
                Customer_Impact__c: { value: 'High' },
                Escalation_Level__c: { value: 1 },
                SLA_Due__c: { value: '2026-06-15T11:00:00.000Z' }
            })
        );
        await flush();

        expect(text(element, 'countdown')).toBe('01:00:00');
        expect(text(element, 'caption')).toBe('Past the SLA due time');
        expect(text(element, 'escalation')).toBe('Level 1');
        expect(element.shadowRoot.querySelector('[data-id="countdown"]').className).toContain(
            'slds-text-color_error'
        );
    });

    it('ticks the countdown down a second', async () => {
        let tick;
        jest.spyOn(global, 'setInterval').mockImplementation((fn) => {
            tick = fn;
            return 7;
        });

        const element = mount(CASE_ID);
        getRecord.emit(
            caseRecord({
                SLA_Due__c: { value: '2026-06-15T13:00:00.000Z' }
            })
        );
        await flush();
        expect(text(element, 'countdown')).toBe('01:00:00');

        Date.now.mockReturnValue(NOW + 1000);
        tick();
        await flush();
        expect(text(element, 'countdown')).toBe('00:59:59');
    });

    it('says when the case has no due date', async () => {
        const element = mount(CASE_ID);
        getRecord.emit(
            caseRecord({
                SLA_Due__c: { value: null },
                First_Response_Due__c: { value: null }
            })
        );
        await flush();

        expect(text(element, 'countdown')).toBe('--:--:--');
        expect(text(element, 'caption')).toBe('No SLA due date on this case yet.');
        expect(text(element, 'due')).toBe('Not set');
        expect(text(element, 'first-response')).toBe('Not set');
    });

    it('shows a record load error', async () => {
        const element = mount(CASE_ID);
        getRecord.error({ message: 'You do not have access to this case.' });
        await flush();

        expect(text(element, 'error')).toBe('You do not have access to this case.');
    });

    it('clears the timer when the component goes away', () => {
        const clearSpy = jest.spyOn(global, 'clearInterval');
        const element = mount(CASE_ID);
        document.body.removeChild(element);
        expect(clearSpy).toHaveBeenCalled();
    });

    it('shows team counts on a page with no case', async () => {
        getTeamStats.mockResolvedValue({
            openCases: 12,
            breached: 3,
            atRisk: 2,
            escalated: 4,
            atRiskHours: 2
        });

        const element = mount();
        await flush();

        expect(getTeamStats).toHaveBeenCalledTimes(1);
        expect(text(element, 'open')).toBe('12');
        expect(text(element, 'breached')).toBe('3');
        expect(text(element, 'at-risk')).toBe('2');
        expect(text(element, 'escalated')).toBe('4');
        expect(text(element, 'at-risk-note')).toContain('next 2 hours');
        expect(element.shadowRoot.querySelector('[data-id="countdown"]')).toBeNull();
    });

    it('joins page errors from the stats call', async () => {
        getTeamStats.mockRejectedValue({
            body: [{ message: 'First problem' }, { message: 'Second problem' }]
        });

        const element = mount();
        await flush();

        expect(text(element, 'stats-error')).toBe('First problem, Second problem');
    });

    it('shows a plain stats error message', async () => {
        getTeamStats.mockRejectedValue({ message: 'Stats failed' });

        const element = mount();
        await flush();

        expect(text(element, 'stats-error')).toBe('Stats failed');
    });

    it('uses a fallback when the stats error has no message', async () => {
        getTeamStats.mockRejectedValue({});

        const element = mount();
        await flush();

        expect(text(element, 'stats-error')).toBe('Something went wrong loading SLA data.');
    });
});
