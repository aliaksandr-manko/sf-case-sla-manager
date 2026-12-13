@IsTest
private class CaseTriggerHandlerTest {
    // Due dates are filled in so the before-save flow leaves them alone.

    @IsTest
    static void overdueCaseIsMovedToTheQueue() {
        Case created = insertCase('Ventilator alarm', 'High', 'New', 'High', hoursFromNow(-2), 0);

        Case row = reload(created.Id);
        System.assertEquals(
            queueId(),
            row.OwnerId,
            'overdue case should sit on the escalation queue'
        );
        System.assertEquals(1, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals('Breached', row.SLA_Status__c);
        System.assertEquals(
            false,
            row.SLA_Breached__c,
            'the checkbox is the hourly job, not the trigger'
        );
        System.assertNotEquals(null, row.Last_Escalated_At__c);

        CaseComment note = [
            SELECT CommentBody, IsPublished
            FROM CaseComment
            WHERE ParentId = :created.Id
        ];
        System.assertEquals(false, note.IsPublished);
        System.assert(note.CommentBody.contains('Case Escalation queue'), note.CommentBody);
        System.assert(note.CommentBody.contains('SLA is overdue'), note.CommentBody);
        System.assert(note.CommentBody.contains('Level 1'), note.CommentBody);
    }

    @IsTest
    static void criticalImpactEscalatesBeforeTheDueTime() {
        Case created = insertCase(
            'Pump failed mid infusion',
            'Medium',
            'New',
            'Critical',
            hoursFromNow(20),
            0
        );

        Case row = reload(created.Id);
        System.assertEquals(queueId(), row.OwnerId);
        System.assertEquals(1, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals('On Track', row.SLA_Status__c);
        System.assertEquals(false, row.SLA_Breached__c);

        String body = commentBody(created.Id);
        System.assert(body.contains('customer impact is Critical'), body);
        System.assert(!body.contains('SLA is overdue'), body);
    }

    @IsTest
    static void escalatedStatusIsMovedToTheQueue() {
        Case created = insertCase(
            'Monitor keeps rebooting',
            'Low',
            'Escalated',
            'Low',
            hoursFromNow(48),
            1
        );

        Case row = reload(created.Id);
        System.assertEquals(queueId(), row.OwnerId);
        System.assertEquals(2, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals('On Track', row.SLA_Status__c);
        System.assert(commentBody(created.Id).contains('status is Escalated'));
    }

    @IsTest
    static void healthyHighPriorityCaseStaysWithTheOwner() {
        Case created = insertCase(
            'How do I export the log',
            'High',
            'Working',
            'Low',
            hoursFromNow(3),
            0
        );

        Case row = reload(created.Id);
        System.assertEquals(UserInfo.getUserId(), row.OwnerId);
        System.assertEquals(0, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals('On Track', row.SLA_Status__c);
        System.assertEquals(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :created.Id]);
    }

    @IsTest
    static void closedCaseIsNotEscalated() {
        Case created = insertCase(
            'Old imaging ticket',
            'Low',
            'Closed',
            'Critical',
            hoursFromNow(-30),
            0
        );

        Case row = reload(created.Id);
        System.assertEquals(UserInfo.getUserId(), row.OwnerId);
        System.assertEquals(0, Integer.valueOf(row.Escalation_Level__c));
        System.assertNotEquals(queueId(), row.OwnerId);
        System.assertEquals(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :created.Id]);
    }

    @IsTest
    static void updatingAnEscalatedCaseDoesNotAddAnotherComment() {
        Case created = insertCase(
            'Lead-off during a case',
            'Medium',
            'New',
            'Low',
            hoursFromNow(-1),
            0
        );
        System.assertEquals(1, [SELECT COUNT() FROM CaseComment WHERE ParentId = :created.Id]);

        created.Description = 'Called the charge nurse back.';
        update created;

        Case row = reload(created.Id);
        System.assertEquals(queueId(), row.OwnerId);
        System.assertEquals(1, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals(1, [SELECT COUNT() FROM CaseComment WHERE ParentId = :created.Id]);
    }

    @IsTest
    static void caseAlreadyOnTheQueueIsLeftAlone() {
        Case created = newCase(
            'Already with the leads',
            'High',
            'New',
            'Critical',
            hoursFromNow(-4),
            2
        );
        created.OwnerId = queueId();
        insert created;

        Case row = reload(created.Id);
        System.assertEquals(queueId(), row.OwnerId);
        System.assertEquals(2, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals(null, row.Last_Escalated_At__c);
        System.assertEquals(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :created.Id]);
    }

    @IsTest
    static void escalationLevelCapsAtThree() {
        Case created = insertCase(
            'Third page already sent',
            'High',
            'Escalated',
            'Critical',
            hoursFromNow(-1),
            3
        );

        Case row = reload(created.Id);
        System.assertEquals(3, Integer.valueOf(row.Escalation_Level__c));
        System.assertEquals(queueId(), row.OwnerId);
        System.assert(commentBody(created.Id).contains('Level 3'));
    }

    @IsTest
    static void bulkOverdueCasesAllMove() {
        List<Case> rows = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(newCase('Bulk alarm ' + i, 'Medium', 'New', 'Low', hoursFromNow(-3), 0));
        }
        insert rows;

        Set<Id> ids = new Map<Id, Case>(rows).keySet();
        Integer moved = [
            SELECT COUNT()
            FROM Case
            WHERE Id IN :ids AND OwnerId = :queueId() AND SLA_Status__c = 'Breached'
        ];
        System.assertEquals(200, moved);
        System.assertEquals(200, [SELECT COUNT() FROM CaseComment WHERE ParentId IN :ids]);
    }

    @IsTest
    static void emptyListIsIgnored() {
        CaseTriggerHandler.handle(new List<Case>());
        CaseTriggerHandler.handle(null);
        System.assertEquals(0, [SELECT COUNT() FROM Case]);
    }

    private static Case insertCase(
        String subject,
        String priority,
        String status,
        String impact,
        Datetime due,
        Integer level
    ) {
        Case row = newCase(subject, priority, status, impact, due, level);
        insert row;
        return row;
    }

    private static Case newCase(
        String subject,
        String priority,
        String status,
        String impact,
        Datetime due,
        Integer level
    ) {
        return new Case(
            Subject = subject,
            Origin = 'Phone',
            Status = status,
            Priority = priority,
            Customer_Impact__c = impact,
            SLA_Due__c = due,
            SLA_Status__c = 'On Track',
            Escalation_Level__c = level
        );
    }

    private static Case reload(Id caseId) {
        return [
            SELECT
                OwnerId,
                Escalation_Level__c,
                SLA_Status__c,
                SLA_Breached__c,
                Last_Escalated_At__c,
                IsClosed
            FROM Case
            WHERE Id = :caseId
        ];
    }

    private static String commentBody(Id caseId) {
        return [SELECT CommentBody FROM CaseComment WHERE ParentId = :caseId].CommentBody;
    }

    private static Id queueId() {
        return [
            SELECT Id
            FROM Group
            WHERE Type = 'Queue' AND DeveloperName = :CaseTriggerHandler.QUEUE_NAME
            LIMIT 1
        ]
        .Id;
    }

    private static Datetime hoursFromNow(Integer hours) {
        return Datetime.now().addHours(hours);
    }
}
