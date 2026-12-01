/**
 * Handles Repair_Part_Usage__c trigger events: defaults unit cost/price snapshots,
 * deducts or restores Spare_Part__c stock, blocks negative stock, and raises a
 * Restock_Order__c when stock reaches the reorder level.
 *
 * Repair_Order__c subtotal sync is intentionally omitted: Parts_Total__c is a
 * roll-up summary and Subtotal__c is a formula, so neither is writable.
 */
public with sharing class RepairPartUsageTriggerHandler {

    private static final String STATUS_REQUESTED = 'Requested';
    private static final String STATUS_ORDERED = 'Ordered';
    private static final String PLACEHOLDER_VENDOR = 'TBD - Auto-generated';
    private static final Decimal MINIMUM_ORDER_QUANTITY = 1;
    private static final Decimal REORDER_MULTIPLIER = 2;

    // Parts already given a restock order in this transaction (guards against recursion/duplicates).
    private static Set<Id> restockedPartIds = new Set<Id>();

    /**
     * Entry point called by RepairPartUsageTrigger.
     */
    public void run() {
        if (Trigger.operationType == null) {
            return;
        }
        switch on Trigger.operationType {
            when BEFORE_INSERT, BEFORE_UPDATE {
                defaultCosts((List<Repair_Part_Usage__c>) Trigger.new);
            }
            when AFTER_INSERT, AFTER_UPDATE, AFTER_DELETE, AFTER_UNDELETE {
                applyStockChanges(buildStockChanges(Trigger.operationType));
            }
            when else {
                return;
            }
        }
    }

    // ------------------------------------------------------------------
    // Cost defaulting (Line_Cost__c and Line_Total__c are formulas, so only
    // the editable snapshot fields are stamped).
    // ------------------------------------------------------------------

    private void defaultCosts(List<Repair_Part_Usage__c> usages) {
        Set<Id> partIds = new Set<Id>();
        for (Repair_Part_Usage__c usage : usages) {
            if (usage.Spare_Part__c != null
                && (usage.Unit_Cost_Snapshot__c == null || usage.Unit_Price__c == null)) {
                partIds.add(usage.Spare_Part__c);
            }
        }
        if (partIds.isEmpty()) {
            return;
        }

        Map<Id, Spare_Part__c> partsById = new InventoryAccess().getParts(partIds);
        for (Repair_Part_Usage__c usage : usages) {
            Spare_Part__c part = partsById.get(usage.Spare_Part__c);
            if (part == null) {
                continue;
            }
            if (usage.Unit_Cost_Snapshot__c == null) {
                usage.Unit_Cost_Snapshot__c = part.Unit_Cost__c;
            }
            if (usage.Unit_Price__c == null) {
                usage.Unit_Price__c = part.Selling_Price__c;
            }
        }
    }

    // ------------------------------------------------------------------
    // Stock deduction / restoration
    // ------------------------------------------------------------------

    private List<StockChange> buildStockChanges(System.TriggerOperation operation) {
        List<StockChange> changes = new List<StockChange>();
        switch on operation {
            when AFTER_INSERT, AFTER_UNDELETE {
                for (Repair_Part_Usage__c usage : (List<Repair_Part_Usage__c>) Trigger.new) {
                    addChange(changes, usage, usage.Spare_Part__c, quantityOf(usage));
                }
            }
            when AFTER_DELETE {
                for (Repair_Part_Usage__c usage : (List<Repair_Part_Usage__c>) Trigger.old) {
                    addChange(changes, usage, usage.Spare_Part__c, -quantityOf(usage));
                }
            }
            when AFTER_UPDATE {
                Map<Id, Repair_Part_Usage__c> oldById = (Map<Id, Repair_Part_Usage__c>) Trigger.oldMap;
                for (Repair_Part_Usage__c usage : (List<Repair_Part_Usage__c>) Trigger.new) {
                    Repair_Part_Usage__c previous = oldById.get(usage.Id);
                    if (previous.Spare_Part__c == usage.Spare_Part__c) {
                        addChange(changes, usage, usage.Spare_Part__c, quantityOf(usage) - quantityOf(previous));
                    } else {
                        addChange(changes, usage, previous.Spare_Part__c, -quantityOf(previous));
                        addChange(changes, usage, usage.Spare_Part__c, quantityOf(usage));
                    }
                }
            }
            when else {
                return changes;
            }
        }
        return changes;
    }

    private void addChange(List<StockChange> changes, Repair_Part_Usage__c usage, Id partId, Decimal delta) {
        if (partId != null && delta != 0) {
            changes.add(new StockChange(usage, partId, delta));
        }
    }

    private Decimal quantityOf(Repair_Part_Usage__c usage) {
        return usage.Quantity_Used__c ?? 0;
    }

    /**
     * Applies deltas against a running per-part balance. Restores (negative deltas)
     * are processed first so they can offset deductions in the same batch. A deduction
     * that would take stock below zero is rejected with addError on its usage record.
     */
    private void applyStockChanges(List<StockChange> changes) {
        if (changes.isEmpty()) {
            return;
        }

        Set<Id> partIds = new Set<Id>();
        for (StockChange change : changes) {
            partIds.add(change.partId);
        }

        InventoryAccess access = new InventoryAccess();
        Map<Id, Spare_Part__c> partsById = access.lockParts(partIds);

        Map<Id, Decimal> balanceByPartId = new Map<Id, Decimal>();
        for (Spare_Part__c part : partsById.values()) {
            balanceByPartId.put(part.Id, part.Stock_Quantity__c ?? 0);
        }

        List<StockChange> ordered = new List<StockChange>();
        for (StockChange change : changes) {
            if (change.delta < 0) {
                ordered.add(change);
            }
        }
        for (StockChange change : changes) {
            if (change.delta > 0) {
                ordered.add(change);
            }
        }

        Set<Id> changedPartIds = new Set<Id>();
        for (StockChange change : ordered) {
            if (!balanceByPartId.containsKey(change.partId)) {
                continue;
            }
            Decimal available = balanceByPartId.get(change.partId);
            Decimal remaining = available - change.delta;
            if (remaining < 0) {
                change.usage.addError(
                    'Insufficient stock for ' + partsById.get(change.partId).Name
                    + '. Available: ' + available + ', additional quantity required: ' + change.delta + '.'
                );
                continue;
            }
            balanceByPartId.put(change.partId, remaining);
            changedPartIds.add(change.partId);
        }

        List<Spare_Part__c> partsToUpdate = new List<Spare_Part__c>();
        List<Spare_Part__c> lowStockParts = new List<Spare_Part__c>();
        for (Id partId : changedPartIds) {
            Spare_Part__c part = partsById.get(partId);
            Decimal newBalance = balanceByPartId.get(partId);
            if (newBalance == (part.Stock_Quantity__c ?? 0)) {
                continue;
            }
            partsToUpdate.add(new Spare_Part__c(Id = partId, Stock_Quantity__c = newBalance));
            if (newBalance <= (part.Reorder_Level__c ?? 0)) {
                lowStockParts.add(new Spare_Part__c(
                    Id = partId,
                    Stock_Quantity__c = newBalance,
                    Reorder_Level__c = part.Reorder_Level__c,
                    Unit_Cost__c = part.Unit_Cost__c
                ));
            }
        }

        if (partsToUpdate.isEmpty()) {
            return;
        }
        access.updateParts(partsToUpdate);
        createRestockOrders(access, lowStockParts);
    }

    // ------------------------------------------------------------------
    // Restock order creation (no duplicates)
    // ------------------------------------------------------------------

    private void createRestockOrders(InventoryAccess access, List<Spare_Part__c> lowStockParts) {
        Set<Id> candidateIds = new Set<Id>();
        for (Spare_Part__c part : lowStockParts) {
            if (!restockedPartIds.contains(part.Id)) {
                candidateIds.add(part.Id);
            }
        }
        if (candidateIds.isEmpty()) {
            return;
        }

        Set<Id> partsWithOpenOrder = access.getPartIdsWithOpenRestock(candidateIds);

        List<Restock_Order__c> newOrders = new List<Restock_Order__c>();
        for (Spare_Part__c part : lowStockParts) {
            if (!candidateIds.contains(part.Id) || partsWithOpenOrder.contains(part.Id)) {
                continue;
            }
            Decimal quantity = Math.max(
                (part.Reorder_Level__c ?? 0) * REORDER_MULTIPLIER - part.Stock_Quantity__c,
                MINIMUM_ORDER_QUANTITY
            );
            newOrders.add(new Restock_Order__c(
                Spare_Part__c = part.Id,
                Order_Quantity__c = quantity,
                Vendor_Name__c = PLACEHOLDER_VENDOR,
                Unit_Purchase_Price__c = part.Unit_Cost__c ?? 0,
                Order_Status__c = STATUS_REQUESTED
            ));
            restockedPartIds.add(part.Id);
        }

        if (!newOrders.isEmpty()) {
            access.insertRestockOrders(newOrders);
        }
    }

    // ------------------------------------------------------------------
    // Inner types
    // ------------------------------------------------------------------

    private class StockChange {
        Repair_Part_Usage__c usage;
        Id partId;
        Decimal delta; // positive deducts stock, negative restores it

        StockChange(Repair_Part_Usage__c usage, Id partId, Decimal delta) {
            this.usage = usage;
            this.partId = partId;
            this.delta = delta;
        }
    }

    /**
     * Automated inventory side effects run in system mode so technicians without direct
     * edit access to Spare_Part__c stock or create access to Restock_Order__c are not blocked.
     */
    private without sharing class InventoryAccess {

        Map<Id, Spare_Part__c> getParts(Set<Id> partIds) {
            return new Map<Id, Spare_Part__c>([
                SELECT Id, Name, Unit_Cost__c, Selling_Price__c
                FROM Spare_Part__c
                WHERE Id IN :partIds
                WITH SYSTEM_MODE
            ]);
        }

        Map<Id, Spare_Part__c> lockParts(Set<Id> partIds) {
            return new Map<Id, Spare_Part__c>([
                SELECT Id, Name, Stock_Quantity__c, Reorder_Level__c, Unit_Cost__c
                FROM Spare_Part__c
                WHERE Id IN :partIds
                WITH SYSTEM_MODE
                FOR UPDATE
            ]);
        }

        void updateParts(List<Spare_Part__c> parts) {
            Database.update(parts, AccessLevel.SYSTEM_MODE);
        }

        Set<Id> getPartIdsWithOpenRestock(Set<Id> partIds) {
            Set<Id> result = new Set<Id>();
            for (Restock_Order__c order : [
                SELECT Spare_Part__c
                FROM Restock_Order__c
                WHERE Spare_Part__c IN :partIds
                AND Order_Status__c IN (:STATUS_REQUESTED, :STATUS_ORDERED)
                WITH SYSTEM_MODE
            ]) {
                result.add(order.Spare_Part__c);
            }
            return result;
        }

        void insertRestockOrders(List<Restock_Order__c> orders) {
            Database.insert(orders, AccessLevel.SYSTEM_MODE);
        }
    }
}
