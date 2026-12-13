// The trigger has to move cases the running user does not own.
// with sharing would block that transfer and roll the whole save back.
public without sharing class CaseTriggerHandler {
    public static final String QUEUE_NAME = 'Case_Escalation';
    public static final Integer MAX_LEVEL = 3;

    private static Boolean inProgress = false;
    private static Boolean queueLookedUp = false;
    private static Id cachedQueueId;

    public static void handle(List<Case> cases) {
        if (inProgress || cases == null || cases.isEmpty()) {
            return;
        }
        inProgress = true;
        try {
            escalate(cases);
        } finally {
            inProgress = false;
        }
    }

    private static void escalate(List<Case> cases) {
        Id queueId = lookupQueueId();
        List<Case> updates = new List<Case>();
        List<CaseComment> comments = new List<CaseComment>();

        for (Case current : cases) {
            if (current.IsClosed == true) {
                continue;
            }
            if (queueId != null && current.OwnerId == queueId) {
                continue;
            }

            Boolean overdue = current.SLA_Due__c != null && current.SLA_Due__c < Datetime.now();
            Boolean criticalImpact = current.Customer_Impact__c == 'Critical';
            Boolean escalatedStatus = current.Status == 'Escalated';
            if (!overdue && !criticalImpact && !escalatedStatus) {
                continue;
            }

            Integer level = nextLevel(current);
            Case row = new Case(Id = current.Id);
            row.Escalation_Level__c = level;
            row.Last_Escalated_At__c = Datetime.now();
            if (overdue) {
                row.SLA_Status__c = 'Breached';
            }
            if (queueId != null) {
                row.OwnerId = queueId;
            }
            updates.add(row);
            comments.add(
                new CaseComment(
                    ParentId = current.Id,
                    IsPublished = false,
                    CommentBody = buildComment(overdue, criticalImpact, escalatedStatus, level)
                )
            );
        }

        if (!updates.isEmpty()) {
            update updates;
        }
        if (!comments.isEmpty()) {
            insert comments;
        }
    }

    private static Integer nextLevel(Case current) {
        Integer level = current.Escalation_Level__c == null
            ? 0
            : Integer.valueOf(current.Escalation_Level__c);
        level++;
        if (level > MAX_LEVEL) {
            level = MAX_LEVEL;
        }
        return level;
    }

    private static String buildComment(
        Boolean overdue,
        Boolean criticalImpact,
        Boolean escalatedStatus,
        Integer level
    ) {
        List<String> reasons = new List<String>();
        if (overdue) {
            reasons.add('SLA is overdue');
        }
        if (criticalImpact) {
            reasons.add('customer impact is Critical');
        }
        if (escalatedStatus) {
            reasons.add('status is Escalated');
        }
        return 'Escalated to the Case Escalation queue. Reason: ' +
            String.join(reasons, ', ') +
            '. Level ' +
            level +
            '.';
    }

    private static Id lookupQueueId() {
        if (!queueLookedUp) {
            queueLookedUp = true;
            List<Group> rows = [
                SELECT Id
                FROM Group
                WHERE Type = 'Queue' AND DeveloperName = :QUEUE_NAME
                LIMIT 1
            ];
            if (!rows.isEmpty()) {
                cachedQueueId = rows[0].Id;
            }
        }
        return cachedQueueId;
    }
}
