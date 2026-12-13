public with sharing class SlaBreachScheduler implements Schedulable {
    public void execute(SchedulableContext context) {
        Database.executeBatch(new SlaBreachBatch(), 200);
    }
}
