@IsTest
private class SlaDashboardControllerTest {
    @IsTest
    static void countsOpenBreachedAtRiskAndEscalated() {
        // Due dates are set so the before-save flow does not overwrite them.
        List<Case> rows = new List<Case>{
            make('Overdue pump', 'New', 'Low', 'Medium', hoursFromNow(-6), 0),
            make('Critical ventilator', 'New', 'Critical', 'High', hoursFromNow(10), 0),
            make('Due inside two hours', 'Working', 'Low', 'Medium', hoursFromNow(1), 0),
            make('Comfortably inside SLA', 'New', 'Low', 'Low', hoursFromNow(48), 0),
            make('Closed and overdue', 'Closed', 'Critical', 'High', hoursFromNow(-12), 2)
        };
        rows[4].SLA_Breached__c = true;
        rows[4].SLA_Status__c = 'Breached';
        insert rows;

        Test.startTest();
        SlaDashboardController.TeamStats stats = SlaDashboardController.getTeamStats();
        Test.stopTest();

        System.assertEquals(4, stats.openCases, 'the closed case is not open');
        System.assertEquals(1, stats.breached, 'only the overdue open case is breached');
        System.assertEquals(1, stats.atRisk);
        System.assertEquals(2, stats.escalated, 'overdue and critical both land on the queue');
        System.assertEquals(SlaDashboardController.AT_RISK_HOURS, stats.atRiskHours);
    }

    private static Case make(
        String subject,
        String status,
        String impact,
        String priority,
        Datetime due,
        Integer level
    ) {
        return new Case(
            Subject = subject,
            Origin = 'Email',
            Status = status,
            Priority = priority,
            Customer_Impact__c = impact,
            SLA_Due__c = due,
            SLA_Status__c = 'On Track',
            Escalation_Level__c = level
        );
    }

    private static Datetime hoursFromNow(Integer hours) {
        return Datetime.now().addHours(hours);
    }
}
