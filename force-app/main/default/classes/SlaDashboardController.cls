public with sharing class SlaDashboardController {
    public static final Integer AT_RISK_HOURS = 2;

    public class TeamStats {
        @AuraEnabled
        public Integer openCases = 0;
        @AuraEnabled
        public Integer breached = 0;
        @AuraEnabled
        public Integer atRisk = 0;
        @AuraEnabled
        public Integer escalated = 0;
        @AuraEnabled
        public Integer atRiskHours = AT_RISK_HOURS;
    }

    @AuraEnabled(cacheable=true)
    public static TeamStats getTeamStats() {
        TeamStats stats = new TeamStats();
        Datetime now = Datetime.now();
        Datetime soon = now.addHours(AT_RISK_HOURS);

        stats.openCases = [
            SELECT COUNT()
            FROM Case
            WHERE IsClosed = FALSE
            WITH USER_MODE
        ];
        stats.breached = [
            SELECT COUNT()
            FROM Case
            WHERE IsClosed = FALSE AND (SLA_Breached__c = TRUE OR SLA_Status__c = 'Breached')
            WITH USER_MODE
        ];
        stats.atRisk = [
            SELECT COUNT()
            FROM Case
            WHERE
                IsClosed = FALSE
                AND SLA_Breached__c = FALSE
                AND SLA_Status__c != 'Breached'
                AND SLA_Due__c >= :now
                AND SLA_Due__c <= :soon
            WITH USER_MODE
        ];
        stats.escalated = [
            SELECT COUNT()
            FROM Case
            WHERE IsClosed = FALSE AND Escalation_Level__c > 0
            WITH USER_MODE
        ];
        return stats;
    }
}
