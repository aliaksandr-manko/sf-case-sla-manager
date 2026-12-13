trigger CaseTrigger on Case(after insert, after update) {
    CaseTriggerHandler.handle(Trigger.new);
}
