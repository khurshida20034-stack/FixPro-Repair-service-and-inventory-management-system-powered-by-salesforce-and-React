trigger RepairOrderTrigger on Repair_Order__c (
    before insert, before update,
    after insert, after update, after delete, after undelete
) {
    new RepairOrderTriggerHandler().run();
}
