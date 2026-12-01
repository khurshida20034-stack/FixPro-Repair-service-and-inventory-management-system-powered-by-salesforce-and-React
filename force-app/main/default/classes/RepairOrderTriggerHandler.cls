/**
 * Handles Repair_Order__c trigger events: resets approval when an approved estimate
 * is increased, blocks assignment to unavailable technicians, and keeps each
 * technician's Availability_Status__c in step with their open workload.
 *
 * Visit charge defaults and the completion date are owned by the
 * Repair_Order_Before_Save_Defaults flow, and Subtotal__c, GST_Amount__c,
 * Grand_Total__c and Net_Profit__c are formulas, so none of them are written here.
 */
public with sharing class RepairOrderTriggerHandler {

    /** Open orders at which a technician is marked Busy. */
    public static final Integer MAX_ACTIVE_ORDERS = 3;

    private static final String APPROVAL_APPROVED = 'Approved';
    private static final String APPROVAL_PENDING = 'Pending';
    private static final String STATUS_COMPLETED = 'Completed';
    private static final String STATUS_CANCELLED = 'Cancelled';
    private static final String TECHNICIAN_AVAILABLE = 'Available';
    private static final String TECHNICIAN_BUSY = 'Busy';
    private static final String TECHNICIAN_ON_LEAVE = 'On Leave';

    private static final Set<String> UNAVAILABLE_TECHNICIAN_STATUSES = new Set<String>{ TECHNICIAN_ON_LEAVE };
    private static final List<String> CLOSED_ORDER_STATUSES = new List<String>{ STATUS_COMPLETED, STATUS_CANCELLED };

    /**
     * Entry point called by RepairOrderTrigger.
     */
    public void run() {
        if (Trigger.operationType == null) {
            return;
        }
        List<Repair_Order__c> newOrders = (List<Repair_Order__c>) Trigger.new;
        Map<Id, Repair_Order__c> oldById = (Map<Id, Repair_Order__c>) Trigger.oldMap;

        switch on Trigger.operationType {
            when BEFORE_INSERT {
                validateTechnicianAvailability(newOrders, null);
            }
            when BEFORE_UPDATE {
                resetApprovalOnEstimateIncrease(newOrders, oldById);
                validateTechnicianAvailability(newOrders, oldById);
            }
            when AFTER_INSERT, AFTER_UPDATE, AFTER_DELETE, AFTER_UNDELETE {
                syncTechnicianWorkload(collectAffectedTechnicianIds());
            }
            when else {
                return;
            }
        }
    }

    // ------------------------------------------------------------------
    // Estimate-hike approval reset
    // ------------------------------------------------------------------

    private void resetApprovalOnEstimateIncrease(List<Repair_Order__c> orders, Map<Id, Repair_Order__c> oldById) {
        for (Repair_Order__c order : orders) {
            Repair_Order__c previous = oldById.get(order.Id);
            if (previous == null || order.Estimated_Cost__c == null) {
                continue;
            }
            if (order.Estimated_Cost__c <= (previous.Estimated_Cost__c ?? 0)) {
                continue;
            }
            if (isApproved(previous)) {
                order.Estimate_Approved__c = false;
                order.Customer_Approval_Status__c = APPROVAL_PENDING;
            }
        }
    }

    private Boolean isApproved(Repair_Order__c order) {
        return order.Estimate_Approved__c == true
            || order.Customer_Approval_Status__c == APPROVAL_APPROVED;
    }

    // ------------------------------------------------------------------
    // Technician availability guard
    // ------------------------------------------------------------------

    private void validateTechnicianAvailability(List<Repair_Order__c> orders, Map<Id, Repair_Order__c> oldById) {
        List<Repair_Order__c> assignedOrders = new List<Repair_Order__c>();
        Set<Id> technicianIds = new Set<Id>();
        for (Repair_Order__c order : orders) {
            if (order.Technician__c == null) {
                continue;
            }
            if (oldById != null && oldById.get(order.Id)?.Technician__c == order.Technician__c) {
                continue;
            }
            assignedOrders.add(order);
            technicianIds.add(order.Technician__c);
        }
        if (assignedOrders.isEmpty()) {
            return;
        }

        Map<Id, Technician__c> techniciansById = new TechnicianAccess().getTechnicians(technicianIds);
        for (Repair_Order__c order : assignedOrders) {
            Technician__c technician = techniciansById.get(order.Technician__c);
            if (technician != null && UNAVAILABLE_TECHNICIAN_STATUSES.contains(technician.Availability_Status__c)) {
                order.addError(
                    'Technician ' + technician.Name + ' cannot be assigned: status is '
                    + technician.Availability_Status__c + '.'
                );
            }
        }
    }

    // ------------------------------------------------------------------
    // Technician workload sync
    // ------------------------------------------------------------------

    private Set<Id> collectAffectedTechnicianIds() {
        Set<Id> technicianIds = new Set<Id>();
        switch on Trigger.operationType {
            when AFTER_INSERT, AFTER_UNDELETE {
                for (Repair_Order__c order : (List<Repair_Order__c>) Trigger.new) {
                    addTechnicianId(technicianIds, order.Technician__c);
                }
            }
            when AFTER_DELETE {
                for (Repair_Order__c order : (List<Repair_Order__c>) Trigger.old) {
                    addTechnicianId(technicianIds, order.Technician__c);
                }
            }
            when AFTER_UPDATE {
                Map<Id, Repair_Order__c> oldById = (Map<Id, Repair_Order__c>) Trigger.oldMap;
                for (Repair_Order__c order : (List<Repair_Order__c>) Trigger.new) {
                    Repair_Order__c previous = oldById.get(order.Id);
                    if (order.Technician__c != previous.Technician__c) {
                        addTechnicianId(technicianIds, previous.Technician__c);
                        addTechnicianId(technicianIds, order.Technician__c);
                    } else if (order.Status__c != previous.Status__c) {
                        addTechnicianId(technicianIds, order.Technician__c);
                    }
                }
            }
            when else {
                return technicianIds;
            }
        }
        return technicianIds;
    }

    private void addTechnicianId(Set<Id> technicianIds, Id technicianId) {
        if (technicianId != null) {
            technicianIds.add(technicianId);
        }
    }

    private void syncTechnicianWorkload(Set<Id> technicianIds) {
        if (technicianIds.isEmpty()) {
            return;
        }

        TechnicianAccess access = new TechnicianAccess();
        Map<Id, Integer> activeCountByTechnicianId = access.countActiveOrders(technicianIds, CLOSED_ORDER_STATUSES);
        Map<Id, Technician__c> techniciansById = access.getTechnicians(technicianIds);

        List<Technician__c> techniciansToUpdate = new List<Technician__c>();
        for (Technician__c technician : techniciansById.values()) {
            if (UNAVAILABLE_TECHNICIAN_STATUSES.contains(technician.Availability_Status__c)) {
                continue;
            }
            Integer activeCount = activeCountByTechnicianId.get(technician.Id) ?? 0;
            String targetStatus = activeCount >= MAX_ACTIVE_ORDERS ? TECHNICIAN_BUSY : TECHNICIAN_AVAILABLE;
            if (technician.Availability_Status__c != targetStatus) {
                techniciansToUpdate.add(new Technician__c(Id = technician.Id, Availability_Status__c = targetStatus));
            }
        }

        if (!techniciansToUpdate.isEmpty()) {
            access.updateTechnicians(techniciansToUpdate);
        }
    }

    // ------------------------------------------------------------------
    // Data access
    // ------------------------------------------------------------------

    /**
     * Workload and availability checks must see every technician and every open order,
     * and write technician status, regardless of the running user's access, so they
     * run in system mode.
     */
    private without sharing class TechnicianAccess {

        Map<Id, Technician__c> getTechnicians(Set<Id> technicianIds) {
            return new Map<Id, Technician__c>([
                SELECT Id, Name, Availability_Status__c
                FROM Technician__c
                WHERE Id IN :technicianIds
                WITH SYSTEM_MODE
            ]);
        }

        Map<Id, Integer> countActiveOrders(Set<Id> technicianIds, List<String> closedStatuses) {
            Map<Id, Integer> countByTechnicianId = new Map<Id, Integer>();
            for (AggregateResult result : [
                SELECT Technician__c technicianId, COUNT(Id) activeCount
                FROM Repair_Order__c
                WHERE Technician__c IN :technicianIds
                AND Status__c NOT IN :closedStatuses
                WITH SYSTEM_MODE
                GROUP BY Technician__c
            ]) {
                countByTechnicianId.put((Id) result.get('technicianId'), (Integer) result.get('activeCount'));
            }
            return countByTechnicianId;
        }

        void updateTechnicians(List<Technician__c> technicians) {
            Database.update(technicians, AccessLevel.SYSTEM_MODE);
        }
    }
}
