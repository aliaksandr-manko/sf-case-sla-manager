@IsTest
private class SlaBreachBatchTest {
    @IsTest
    static void flagsOpenOverdueCases() {
        Case overdue = makeCase('Open overdue', 'New', hoursAgo(5));
        Case justMissed = makeCase('Just missed', 'Working', hoursAgo(1));
        Case stillOpen = makeCase('Still in SLA', 'New', hoursAhead(30));
        Case closed = makeCase('Closed overdue', 'Closed', hoursAgo(48));
        insert new List<Case>{ overdue, justMissed, stillOpen, closed };

        // The trigger already moved the two open overdue cases. The checkbox stays false
        // until this job runs, which is what makes them show up in the query.
        System.assertEquals(false, reload(overdue.Id).SLA_Breached__c);
        System.assertEquals(queueId(), reload(overdue.Id).OwnerId);

        Test.startTest();
        Database.executeBatch(new SlaBreachBatch(), 50);
        Test.stopTest();

        Case overdueAfter = reload(overdue.Id);
        System.assertEquals(true, overdueAfter.SLA_Breached__c);
        System.assertEquals('Breached', overdueAfter.SLA_Status__c);
        System.assertEquals(queueId(), overdueAfter.OwnerId);

        Case missedAfter = reload(justMissed.Id);
        System.assertEquals(true, missedAfter.SLA_Breached__c);
        System.assertEquals('Breached', missedAfter.SLA_Status__c);

        Case openAfter = reload(stillOpen.Id);
        System.assertEquals(false, openAfter.SLA_Breached__c);
        System.assertEquals('On Track', openAfter.SLA_Status__c);
        System.assertEquals(UserInfo.getUserId(), openAfter.OwnerId);

        Case closedAfter = reload(closed.Id);
        System.assertEquals(false, closedAfter.SLA_Breached__c);
        System.assertNotEquals(queueId(), closedAfter.OwnerId);

        // One comment from the insert trigger, and none extra from the job's update.
        System.assertEquals(2, [SELECT COUNT() FROM CaseComment]);
    }

    @IsTest
    static void schedulerSubmitsTheBatch() {
        Test.startTest();
        String jobId = System.schedule(
            'SLA breach sweep ' + Datetime.now().getTime(),
            '0 0 7 * * ?',
            new SlaBreachScheduler()
        );
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM CronTrigger WHERE Id = :jobId]);
        Integer batches = [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'SlaBreachBatch'
        ];
        System.assert(batches > 0, 'the schedule should enqueue SlaBreachBatch');
    }

    private static Case makeCase(String subject, String status, Datetime due) {
        return new Case(
            Subject = subject,
            Origin = 'Phone',
            Status = status,
            Priority = 'Medium',
            Customer_Impact__c = 'Low',
            SLA_Due__c = due,
            SLA_Status__c = 'On Track',
            Escalation_Level__c = 0
        );
    }

    private static Case reload(Id caseId) {
        return [
            SELECT SLA_Breached__c, SLA_Status__c, OwnerId, IsClosed
            FROM Case
            WHERE Id = :caseId
        ];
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

    private static Datetime hoursAgo(Integer hours) {
        return Datetime.now().addHours(-hours);
    }

    private static Datetime hoursAhead(Integer hours) {
        return Datetime.now().addHours(hours);
    }
}
