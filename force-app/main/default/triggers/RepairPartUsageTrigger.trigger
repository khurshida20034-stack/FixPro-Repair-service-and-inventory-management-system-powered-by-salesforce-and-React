trigger RepairPartUsageTrigger on Repair_Part_Usage__c (
    before insert,
    before update,
    after insert,
    after update,
    after delete,
    after undelete
) {
    new RepairPartUsageTriggerHandler().run();
}
