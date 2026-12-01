@IsTest
private class RepairOrderTriggerTest {

    private static Integer counter = 0;

    @IsTest
    static void runOutsideTriggerContextIsNoOp() {
        Test.startTest();
        new RepairOrderTriggerHandler().run();
        Test.stopTest();
        Assert.isTrue(true, 'Calling run() outside a trigger context should safely return.');
    }

    // ------------------------------------------------------------------
    // Estimate-hike approval reset
    // ------------------------------------------------------------------

    @IsTest
    static void estimateIncreaseResetsApprovalWhenCheckboxApproved() {
        Contact customer = createCustomer();
        Repair_Order__c ro = buildOrder(customer.Id, null);
        ro.Estimate_Approved__c = true;
        ro.Customer_Approval_Status__c = 'Not Required';
        ro.Estimated_Cost__c = 1000;
        insert ro;

        Test.startTest();
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = 1500);
        Test.stopTest();

        Repair_Order__c updated = [
            SELECT Estimate_Approved__c, Customer_Approval_Status__c
            FROM Repair_Order__c
            WHERE Id = :ro.Id
        ];
        Assert.isFalse(updated.Estimate_Approved__c, 'Estimate_Approved__c should reset to false on cost hike');
        Assert.areEqual('Pending', updated.Customer_Approval_Status__c, 'Customer_Approval_Status__c should reset to Pending');
    }

    @IsTest
    static void estimateIncreaseFromNullResetsApprovalWhenStatusApproved() {
        Contact customer = createCustomer();
        Repair_Order__c ro = buildOrder(customer.Id, null);
        ro.Estimate_Approved__c = false;
        ro.Customer_Approval_Status__c = 'Approved';
        ro.Estimated_Cost__c = null;
        insert ro;

        Test.startTest();
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = 800);
        Test.stopTest();

        Repair_Order__c updated = [
            SELECT Estimate_Approved__c, Customer_Approval_Status__c
            FROM Repair_Order__c
            WHERE Id = :ro.Id
        ];
        Assert.isFalse(updated.Estimate_Approved__c, 'Estimate_Approved__c should remain false');
        Assert.areEqual('Pending', updated.Customer_Approval_Status__c, 'Status-based approval should reset to Pending');
    }

    @IsTest
    static void estimateUnchangedDecreasedOrNullKeepsApproval() {
        Contact customer = createCustomer();
        Repair_Order__c ro = buildOrder(customer.Id, null);
        ro.Estimate_Approved__c = true;
        ro.Customer_Approval_Status__c = 'Approved';
        ro.Estimated_Cost__c = 1200;
        insert ro;

        Test.startTest();
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = 1200);
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = 900);
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = null);
        Test.stopTest();

        Repair_Order__c updated = [
            SELECT Estimate_Approved__c, Customer_Approval_Status__c
            FROM Repair_Order__c
            WHERE Id = :ro.Id
        ];
        Assert.isTrue(updated.Estimate_Approved__c, 'Approval checkbox should stay true when estimate does not increase');
        Assert.areEqual('Approved', updated.Customer_Approval_Status__c, 'Approval status should stay Approved');
    }

    @IsTest
    static void estimateIncreaseOnUnapprovedOrderDoesNotChangeStatus() {
        Contact customer = createCustomer();
        Repair_Order__c ro = buildOrder(customer.Id, null);
        ro.Estimate_Approved__c = false;
        ro.Customer_Approval_Status__c = 'Not Required';
        ro.Estimated_Cost__c = 500;
        insert ro;

        Test.startTest();
        update new Repair_Order__c(Id = ro.Id, Estimated_Cost__c = 900);
        Test.stopTest();

        Repair_Order__c updated = [
            SELECT Customer_Approval_Status__c
            FROM Repair_Order__c
            WHERE Id = :ro.Id
        ];
        Assert.areEqual('Not Required', updated.Customer_Approval_Status__c, 'Unapproved order status should stay unchanged');
    }

    // ------------------------------------------------------------------
    // Technician availability guard
    // ------------------------------------------------------------------

    @IsTest
    static void insertWithOnLeaveTechnicianIsRejected() {
        Contact customer = createCustomer();
        Technician__c onLeaveTech = createTechnician('Leave Tech', 'On Leave');
        Repair_Order__c ro = buildOrder(customer.Id, onLeaveTech.Id);

        Test.startTest();
        Database.SaveResult result = Database.insert(ro, false);
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'Assigning an On Leave technician on insert should fail');
        Assert.isTrue(
            result.getErrors()[0].getMessage().contains('On Leave'),
            'Error message should mention On Leave status'
        );
    }

    @IsTest
    static void reassignToOnLeaveTechnicianIsRejected() {
        Contact customer = createCustomer();
        Technician__c availableTech = createTechnician('Avail Tech', 'Available');
        Technician__c onLeaveTech = createTechnician('Leave Tech 2', 'On Leave');
        Repair_Order__c ro = buildOrder(customer.Id, availableTech.Id);
        insert ro;

        Test.startTest();
        Database.SaveResult result = Database.update(
            new Repair_Order__c(Id = ro.Id, Technician__c = onLeaveTech.Id),
            false
        );
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'Reassigning to an On Leave technician should fail');
        Assert.isTrue(
            result.getErrors()[0].getMessage().contains('On Leave'),
            'Error message should mention On Leave status'
        );
    }

    @IsTest
    static void existingOrderForOnLeaveTechnicianIsAllowedAndStatusNotOverwritten() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Going On Leave', 'Available');
        Repair_Order__c ro = buildOrder(customer.Id, tech.Id);
        insert ro;

        update new Technician__c(Id = tech.Id, Availability_Status__c = 'On Leave');

        Test.startTest();
        update new Repair_Order__c(
            Id = ro.Id,
            Status__c = 'Cancelled',
            Cancellation_Reason__c = 'Customer rescheduled'
        );
        Test.stopTest();

        Assert.areEqual('On Leave', statusOf(tech.Id), 'Workload sync must never overwrite On Leave status');
    }

    // ------------------------------------------------------------------
    // Technician workload sync
    // ------------------------------------------------------------------

    @IsTest
    static void assigningThreeOpenOrdersMarksTechnicianBusy() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Busy Tech', 'Available');

        List<Repair_Order__c> firstTwo = new List<Repair_Order__c>{
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id)
        };
        insert firstTwo;
        Assert.areEqual('Available', statusOf(tech.Id), 'Technician with 2 open orders should stay Available');

        Test.startTest();
        insert buildOrder(customer.Id, tech.Id);
        Test.stopTest();

        Assert.areEqual('Busy', statusOf(tech.Id), 'Technician with 3 open orders should flip to Busy');
    }

    @IsTest
    static void completingOrderReturnsTechnicianToAvailable() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Complete Tech', 'Available');
        List<Repair_Order__c> orders = new List<Repair_Order__c>{
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id)
        };
        insert orders;
        Assert.areEqual('Busy', statusOf(tech.Id), 'Precondition: technician should be Busy');

        Test.startTest();
        update new Repair_Order__c(
            Id = orders[0].Id,
            Status__c = 'Completed',
            Payment_Status__c = 'Paid',
            Customer_Approval_Status__c = 'Approved',
            Estimate_Approved__c = true
        );
        Test.stopTest();

        Assert.areEqual('Available', statusOf(tech.Id), 'Closing an order should flip technician back to Available');
    }

    @IsTest
    static void cancellingOrderReturnsTechnicianToAvailable() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Cancel Tech', 'Available');
        List<Repair_Order__c> orders = new List<Repair_Order__c>{
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id)
        };
        insert orders;
        Assert.areEqual('Busy', statusOf(tech.Id), 'Precondition: technician should be Busy');

        Test.startTest();
        update new Repair_Order__c(
            Id = orders[0].Id,
            Status__c = 'Cancelled',
            Cancellation_Reason__c = 'Parts discontinued'
        );
        Test.stopTest();

        Assert.areEqual('Available', statusOf(tech.Id), 'Cancelling an order should flip technician back to Available');
    }

    @IsTest
    static void reassigningOrderUpdatesBothTechnicians() {
        Contact customer = createCustomer();
        Technician__c techA = createTechnician('Tech A', 'Available');
        Technician__c techB = createTechnician('Tech B', 'Available');

        List<Repair_Order__c> orders = new List<Repair_Order__c>{
            buildOrder(customer.Id, techA.Id),
            buildOrder(customer.Id, techA.Id),
            buildOrder(customer.Id, techA.Id),
            buildOrder(customer.Id, techB.Id),
            buildOrder(customer.Id, techB.Id)
        };
        insert orders;

        Assert.areEqual('Busy', statusOf(techA.Id), 'Precondition: Tech A should be Busy with 3 orders');
        Assert.areEqual('Available', statusOf(techB.Id), 'Precondition: Tech B should be Available with 2 orders');

        Test.startTest();
        update new Repair_Order__c(Id = orders[0].Id, Technician__c = techB.Id);
        Test.stopTest();

        Assert.areEqual('Available', statusOf(techA.Id), 'Tech A should flip to Available after losing an order');
        Assert.areEqual('Busy', statusOf(techB.Id), 'Tech B should flip to Busy after reaching 3 orders');
    }

    @IsTest
    static void deleteAndUndeleteSyncTechnicianWorkload() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Delete Tech', 'Available');
        List<Repair_Order__c> orders = new List<Repair_Order__c>{
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id),
            buildOrder(customer.Id, tech.Id)
        };
        insert orders;
        Assert.areEqual('Busy', statusOf(tech.Id), 'Precondition: technician should be Busy');

        Test.startTest();
        delete orders[0];
        Assert.areEqual('Available', statusOf(tech.Id), 'Deleting 3rd order should flip technician to Available');

        undelete orders[0];
        Test.stopTest();

        Assert.areEqual('Busy', statusOf(tech.Id), 'Undeleting 3rd order should flip technician back to Busy');
    }

    @IsTest
    static void unrelatedFieldUpdateLeavesWorkloadUnchanged() {
        Contact customer = createCustomer();
        Technician__c tech = createTechnician('Noop Tech', 'Available');
        Repair_Order__c ro = buildOrder(customer.Id, tech.Id);
        insert ro;

        Test.startTest();
        update new Repair_Order__c(Id = ro.Id, Device_Model__c = 'ThinkPad X1 Carbon');
        Test.stopTest();

        Assert.areEqual('Available', statusOf(tech.Id), 'Updating Device_Model__c should keep technician Available');
    }

    // ------------------------------------------------------------------
    // Bulk test (60+ orders across 20 technicians)
    // ------------------------------------------------------------------

    @IsTest
    static void bulkInsertAndCancelAcrossMultipleTechnicians() {
        Contact customer = createCustomer();
        List<Technician__c> techs = new List<Technician__c>();
        for (Integer i = 0; i < 20; i++) {
            techs.add(new Technician__c(
                Name = 'Bulk Tech ' + i,
                Email__c = 'bulktech' + (++counter) + '@fixpro.test',
                Specialization__c = 'Laptop',
                Availability_Status__c = 'Available'
            ));
        }
        insert techs;

        // First 15 techs get 3 orders each (45 -> Busy); last 5 techs get 2 orders each (10 -> Available)
        List<Repair_Order__c> bulkOrders = new List<Repair_Order__c>();
        for (Integer i = 0; i < 20; i++) {
            Integer orderCount = i < 15 ? 3 : 2;
            for (Integer j = 0; j < orderCount; j++) {
                bulkOrders.add(buildOrder(customer.Id, techs[i].Id));
            }
        }

        Test.startTest();
        insert bulkOrders;

        Map<Id, Technician__c> afterInsert = new Map<Id, Technician__c>([
            SELECT Id, Availability_Status__c FROM Technician__c WHERE Id IN :techs
        ]);
        for (Integer i = 0; i < 20; i++) {
            String expected = i < 15 ? 'Busy' : 'Available';
            Assert.areEqual(expected, afterInsert.get(techs[i].Id).Availability_Status__c, 'Unexpected status for tech ' + i);
        }

        // Cancel one order from each of the 15 busy technicians
        List<Repair_Order__c> toCancel = new List<Repair_Order__c>();
        for (Integer i = 0; i < 15; i++) {
            toCancel.add(new Repair_Order__c(
                Id = bulkOrders[i * 3].Id,
                Status__c = 'Cancelled',
                Cancellation_Reason__c = 'Bulk cancellation test'
            ));
        }
        update toCancel;
        Test.stopTest();

        Map<Id, Technician__c> afterCancel = new Map<Id, Technician__c>([
            SELECT Id, Availability_Status__c FROM Technician__c WHERE Id IN :techs
        ]);
        for (Technician__c t : afterCancel.values()) {
            Assert.areEqual('Available', t.Availability_Status__c, 'All technicians should be Available after bulk cancel');
        }
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static Contact createCustomer() {
        Contact c = new Contact(LastName = 'RO Customer ' + (++counter));
        insert c;
        return c;
    }

    private static Technician__c createTechnician(String name, String status) {
        Technician__c tech = new Technician__c(
            Name = name,
            Email__c = 'tech' + (++counter) + '@fixpro.test',
            Specialization__c = 'Laptop',
            Availability_Status__c = status
        );
        insert tech;
        return tech;
    }

    private static Repair_Order__c buildOrder(Id customerId, Id technicianId) {
        return new Repair_Order__c(
            Customer__c = customerId,
            Technician__c = technicianId,
            Device_Type__c = 'Laptop',
            Device_Model__c = 'Dell Latitude 5420',
            Customer_Approval_Status__c = 'Not Required',
            Payment_Status__c = 'Pending',
            Priority__c = 'Medium',
            Service_Mode__c = 'In-Shop',
            Status__c = 'New',
            Estimated_Cost__c = 1000
        );
    }

    private static String statusOf(Id technicianId) {
        return [SELECT Availability_Status__c FROM Technician__c WHERE Id = :technicianId LIMIT 1].Availability_Status__c;
    }
}
