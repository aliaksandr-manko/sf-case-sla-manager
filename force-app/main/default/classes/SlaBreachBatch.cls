// Sees every open case, not only rows shared with the user who scheduled the job.
public without sharing class SlaBreachBatch implements Database.Batchable<SObject>, Database.Stateful {
    private Integer flaggedCount = 0;

    public Database.QueryLocator start(Database.BatchableContext context) {
        Datetime now = Datetime.now();
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM Case
                WHERE IsClosed = FALSE AND SLA_Breached__c = FALSE AND SLA_Due__c < :now
            ]
        );
    }

    public void execute(Database.BatchableContext context, List<Case> scope) {
        List<Case> updates = new List<Case>();
        for (Case current : scope) {
            current.SLA_Breached__c = true;
            current.SLA_Status__c = 'Breached';
            updates.add(current);
        }
        if (!updates.isEmpty()) {
            update updates;
            flaggedCount += updates.size();
        }
    }

    public void finish(Database.BatchableContext context) {
        System.debug(LoggingLevel.INFO, 'SLA breach batch flagged ' + flaggedCount + ' case(s).');
    }
}
