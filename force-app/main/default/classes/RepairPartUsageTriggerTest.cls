@IsTest
private class RepairPartUsageTriggerTest {

    private static final String PLACEHOLDER_VENDOR = 'TBD - Auto-generated';
    private static final Decimal UNIT_COST = 12;
    private static final Decimal SELLING_PRICE = 20;
    private static Integer skuCounter = 0;

    // ------------------------------------------------------------------
    // Insert
    // ------------------------------------------------------------------

    @IsTest
    static void insertDefaultsCostsAndDeductsStock() {
        Spare_Part__c part = createPart('Brake Pad', 100, 10);
        Repair_Order__c order = createOrder();

        Test.startTest();
        Repair_Part_Usage__c usage = new Repair_Part_Usage__c(
            Repair_Order__c = order.Id,
            Spare_Part__c = part.Id,
            Quantity_Used__c = 5
        );
        insert usage;
        Test.stopTest();

        Repair_Part_Usage__c saved = [
            SELECT Unit_Cost_Snapshot__c, Unit_Price__c
            FROM Repair_Part_Usage__c
            WHERE Id = :usage.Id
            LIMIT 1
        ];
        assertDecimal(UNIT_COST, saved.Unit_Cost_Snapshot__c, 'Unit cost snapshot should default from the spare part');
        assertDecimal(SELLING_PRICE, saved.Unit_Price__c, 'Unit price should default from the spare part selling price');
        assertDecimal(95, stockOf(part.Id), 'Stock should be reduced by the quantity used');
        Assert.areEqual(0, restockOrdersFor(part.Id).size(), 'No restock order is expected while stock is above the reorder level');
    }

    @IsTest
    static void insertKeepsExplicitCostAndPrice() {
        Spare_Part__c part = createPart('Air Filter', 50, 5);
        Repair_Order__c order = createOrder();

        Test.startTest();
        Repair_Part_Usage__c usage = new Repair_Part_Usage__c(
            Repair_Order__c = order.Id,
            Spare_Part__c = part.Id,
            Quantity_Used__c = 2,
            Unit_Cost_Snapshot__c = 7,
            Unit_Price__c = 9
        );
        insert usage;
        Test.stopTest();

        Repair_Part_Usage__c saved = [
            SELECT Unit_Cost_Snapshot__c, Unit_Price__c
            FROM Repair_Part_Usage__c
            WHERE Id = :usage.Id
            LIMIT 1
        ];
        assertDecimal(7, saved.Unit_Cost_Snapshot__c, 'Explicit unit cost snapshot should be preserved');
        assertDecimal(9, saved.Unit_Price__c, 'Explicit unit price should be preserved');
        assertDecimal(48, stockOf(part.Id), 'Stock should still be deducted');
    }

    // ------------------------------------------------------------------
    // Update
    // ------------------------------------------------------------------

    @IsTest
    static void updateIncreasingQuantityDeductsDifference() {
        Spare_Part__c part = createPart('Spark Plug', 100, 10);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 5);
        assertDecimal(95, stockOf(part.Id), 'Precondition: initial deduction');

        Test.startTest();
        update new Repair_Part_Usage__c(Id = usage.Id, Quantity_Used__c = 8);
        Test.stopTest();

        assertDecimal(92, stockOf(part.Id), 'Only the additional 3 units should be deducted');
    }

    @IsTest
    static void updateDecreasingQuantityRestoresDifference() {
        Spare_Part__c part = createPart('Oil Filter', 100, 10);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 5);

        Test.startTest();
        update new Repair_Part_Usage__c(Id = usage.Id, Quantity_Used__c = 2);
        Test.stopTest();

        assertDecimal(98, stockOf(part.Id), 'The 3 unused units should be restored');
    }

    @IsTest
    static void updateSwitchingSparePartMovesStock() {
        Spare_Part__c partA = createPart('Clutch Plate', 100, 10);
        Spare_Part__c partB = createPart('Gasket', 60, 10);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, partA.Id, 5);
        assertDecimal(95, stockOf(partA.Id), 'Precondition: part A deducted');

        Test.startTest();
        update new Repair_Part_Usage__c(Id = usage.Id, Spare_Part__c = partB.Id);
        Test.stopTest();

        assertDecimal(100, stockOf(partA.Id), 'Original part should be fully restored');
        assertDecimal(55, stockOf(partB.Id), 'New part should be deducted');
    }

    @IsTest
    static void updateWithoutStockImpactLeavesStockUnchanged() {
        Spare_Part__c part = createPart('Wiper Blade', 40, 5);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 4);

        Test.startTest();
        update new Repair_Part_Usage__c(Id = usage.Id, Unit_Price__c = 33);
        Test.stopTest();

        assertDecimal(36, stockOf(part.Id), 'Stock should not change when quantity and part are unchanged');
    }

    @IsTest
    static void updateBeyondAvailableStockIsRejected() {
        Spare_Part__c part = createPart('Radiator Hose', 10, 0);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 5);
        assertDecimal(5, stockOf(part.Id), 'Precondition: 5 units left');

        Test.startTest();
        Database.SaveResult result = Database.update(new Repair_Part_Usage__c(Id = usage.Id, Quantity_Used__c = 20), false);
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'Update that exceeds stock should fail');
        Assert.isTrue(result.getErrors()[0].getMessage().contains('Insufficient stock'), 'Error should explain the stock shortage');
        assertDecimal(5, stockOf(part.Id), 'Stock should be unchanged after a rejected update');
    }

    // ------------------------------------------------------------------
    // Delete / Undelete
    // ------------------------------------------------------------------

    @IsTest
    static void deleteRestoresStock() {
        Spare_Part__c part = createPart('Timing Belt', 100, 10);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 6);
        assertDecimal(94, stockOf(part.Id), 'Precondition: stock deducted');

        Test.startTest();
        delete usage;
        Test.stopTest();

        assertDecimal(100, stockOf(part.Id), 'Deleting the usage should restore stock');
    }

    @IsTest
    static void undeleteDeductsStockAgain() {
        Spare_Part__c part = createPart('Water Pump', 100, 10);
        Repair_Part_Usage__c usage = createUsage(createOrder().Id, part.Id, 6);
        delete usage;
        assertDecimal(100, stockOf(part.Id), 'Precondition: stock restored after delete');

        Test.startTest();
        undelete usage;
        Test.stopTest();

        assertDecimal(94, stockOf(part.Id), 'Undeleting the usage should deduct stock again');
    }

    // ------------------------------------------------------------------
    // Insufficient stock
    // ------------------------------------------------------------------

    @IsTest
    static void insertExceedingStockIsRejected() {
        Spare_Part__c part = createPart('Shock Absorber', 5, 0);
        Repair_Order__c order = createOrder();

        Test.startTest();
        Database.SaveResult result = Database.insert(
            new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = part.Id, Quantity_Used__c = 10),
            false
        );
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'Insert that exceeds stock should fail');
        Assert.isTrue(result.getErrors()[0].getMessage().contains('Insufficient stock'), 'Error should explain the stock shortage');
        assertDecimal(5, stockOf(part.Id), 'Stock must never go negative');
        Assert.areEqual(0, [SELECT COUNT() FROM Repair_Part_Usage__c WHERE Spare_Part__c = :part.Id], 'No usage record should be saved');
    }

    @IsTest
    static void partialBatchRejectsOnlyTheRecordThatRunsOutOfStock() {
        Spare_Part__c part = createPart('Fuel Pump', 10, 0);
        Repair_Order__c order = createOrder();
        List<Repair_Part_Usage__c> usages = new List<Repair_Part_Usage__c>{
            new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = part.Id, Quantity_Used__c = 6),
            new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = part.Id, Quantity_Used__c = 6)
        };

        Test.startTest();
        List<Database.SaveResult> results = Database.insert(usages, false);
        Test.stopTest();

        Assert.isTrue(results[0].isSuccess(), 'First line fits within stock');
        Assert.isFalse(results[1].isSuccess(), 'Second line exceeds remaining stock');
        assertDecimal(4, stockOf(part.Id), 'Only the first line should be deducted');
    }

    // ------------------------------------------------------------------
    // Auto-restock
    // ------------------------------------------------------------------

    @IsTest
    static void restockOrderCreatedWhenStockReachesReorderLevel() {
        Spare_Part__c part = createPart('Headlight Bulb', 20, 10);

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 10);
        Test.stopTest();

        assertDecimal(10, stockOf(part.Id), 'Stock should equal the reorder level');
        List<Restock_Order__c> restocks = restockOrdersFor(part.Id);
        Assert.areEqual(1, restocks.size(), 'A restock order should be created at the reorder level');
        Assert.areEqual(PLACEHOLDER_VENDOR, restocks[0].Vendor_Name__c, 'Vendor should use the placeholder');
        assertDecimal(10, restocks[0].Order_Quantity__c, 'Quantity should be reorder level * 2 - stock');
        assertDecimal(UNIT_COST, restocks[0].Unit_Purchase_Price__c, 'Purchase price should come from the part unit cost');
        Assert.areEqual('Requested', restocks[0].Order_Status__c, 'New restock orders start as Requested');
    }

    @IsTest
    static void restockOrderCreatedWhenStockFallsBelowReorderLevel() {
        Spare_Part__c part = createPart('Battery', 20, 10);

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 15);
        Test.stopTest();

        assertDecimal(5, stockOf(part.Id), 'Stock should be below the reorder level');
        List<Restock_Order__c> restocks = restockOrdersFor(part.Id);
        Assert.areEqual(1, restocks.size(), 'A restock order should be created below the reorder level');
        assertDecimal(15, restocks[0].Order_Quantity__c, 'Quantity should be 10 * 2 - 5');
    }

    @IsTest
    static void restockQuantityHasMinimumOfOne() {
        Spare_Part__c part = createPart('Fuse', 3, 0);

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 3);
        Test.stopTest();

        assertDecimal(0, stockOf(part.Id), 'Stock should be depleted');
        List<Restock_Order__c> restocks = restockOrdersFor(part.Id);
        Assert.areEqual(1, restocks.size(), 'A restock order should be created at zero stock');
        assertDecimal(1, restocks[0].Order_Quantity__c, 'Quantity should never be below 1');
    }

    @IsTest
    static void noRestockOrderWhileStockAboveReorderLevel() {
        Spare_Part__c part = createPart('Mud Flap', 100, 10);

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 20);
        Test.stopTest();

        Assert.areEqual(0, restockOrdersFor(part.Id).size(), 'Stock is still above the reorder level');
    }

    @IsTest
    static void noDuplicateRestockOrderForSubsequentUsage() {
        Spare_Part__c part = createPart('Tail Light', 20, 10);
        Repair_Order__c order = createOrder();

        Test.startTest();
        createUsage(order.Id, part.Id, 10);
        createUsage(order.Id, part.Id, 2);
        Test.stopTest();

        assertDecimal(8, stockOf(part.Id), 'Both deductions should apply');
        Assert.areEqual(1, restockOrdersFor(part.Id).size(), 'Only one open restock order should exist');
    }

    @IsTest
    static void noNewRestockOrderWhenOpenOrderAlreadyExists() {
        Spare_Part__c part = createPart('Coolant Hose', 20, 10);
        insert new Restock_Order__c(
            Spare_Part__c = part.Id,
            Order_Quantity__c = 50,
            Vendor_Name__c = 'Existing Vendor',
            Unit_Purchase_Price__c = 11,
            Order_Status__c = 'Ordered'
        );

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 15);
        Test.stopTest();

        List<Restock_Order__c> restocks = restockOrdersFor(part.Id);
        Assert.areEqual(1, restocks.size(), 'An existing open restock order should prevent a duplicate');
        Assert.areEqual('Existing Vendor', restocks[0].Vendor_Name__c, 'The original restock order should be untouched');
    }

    @IsTest
    static void closedRestockOrderDoesNotBlockNewOne() {
        Spare_Part__c part = createPart('Axle Seal', 20, 10);
        insert new Restock_Order__c(
            Spare_Part__c = part.Id,
            Order_Quantity__c = 50,
            Vendor_Name__c = 'Old Vendor',
            Unit_Purchase_Price__c = 11,
            Order_Status__c = 'Received'
        );

        Test.startTest();
        createUsage(createOrder().Id, part.Id, 15);
        Test.stopTest();

        Assert.areEqual(2, restockOrdersFor(part.Id).size(), 'A received order is not open, so a new restock order is expected');
    }

    // ------------------------------------------------------------------
    // Bulk
    // ------------------------------------------------------------------

    @IsTest
    static void bulkInsertDeductsStockForManyRecords() {
        Spare_Part__c part = createPart('Bolt', 1000, 10);
        Repair_Order__c order = createOrder();
        List<Repair_Part_Usage__c> usages = new List<Repair_Part_Usage__c>();
        for (Integer i = 0; i < 60; i++) {
            usages.add(new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = part.Id, Quantity_Used__c = 2));
        }

        Test.startTest();
        insert usages;
        Test.stopTest();

        assertDecimal(880, stockOf(part.Id), '60 lines of 2 units should deduct 120');
        Assert.areEqual(60, [SELECT COUNT() FROM Repair_Part_Usage__c WHERE Spare_Part__c = :part.Id], 'All usages should be saved');
        Assert.areEqual(0, [SELECT COUNT() FROM Repair_Part_Usage__c WHERE Spare_Part__c = :part.Id AND Unit_Cost_Snapshot__c = null], 'All usages should have a defaulted cost');
    }

    @IsTest
    static void bulkInsertAcrossPartsCreatesSingleRestockPerPart() {
        Spare_Part__c lowPart = createPart('Washer', 70, 15);
        Spare_Part__c highPart = createPart('Nut', 500, 10);
        Repair_Order__c order = createOrder();
        List<Repair_Part_Usage__c> usages = new List<Repair_Part_Usage__c>();
        for (Integer i = 0; i < 60; i++) {
            usages.add(new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = lowPart.Id, Quantity_Used__c = 1));
        }
        for (Integer i = 0; i < 10; i++) {
            usages.add(new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = highPart.Id, Quantity_Used__c = 1));
        }

        Test.startTest();
        insert usages;
        Test.stopTest();

        assertDecimal(10, stockOf(lowPart.Id), 'Low part should be deducted by 60');
        assertDecimal(490, stockOf(highPart.Id), 'High part should be deducted by 10');
        List<Restock_Order__c> lowRestocks = restockOrdersFor(lowPart.Id);
        Assert.areEqual(1, lowRestocks.size(), 'Exactly one restock order for the low-stock part');
        assertDecimal(20, lowRestocks[0].Order_Quantity__c, 'Quantity should be 15 * 2 - 10');
        Assert.areEqual(0, restockOrdersFor(highPart.Id).size(), 'No restock order for the well-stocked part');
    }

    @IsTest
    static void bulkDeleteRestoresStockForManyRecords() {
        Spare_Part__c part = createPart('Rivet', 500, 10);
        Repair_Order__c order = createOrder();
        List<Repair_Part_Usage__c> usages = new List<Repair_Part_Usage__c>();
        for (Integer i = 0; i < 55; i++) {
            usages.add(new Repair_Part_Usage__c(Repair_Order__c = order.Id, Spare_Part__c = part.Id, Quantity_Used__c = 3));
        }
        insert usages;
        assertDecimal(335, stockOf(part.Id), 'Precondition: 165 units deducted');

        Test.startTest();
        delete usages;
        Test.stopTest();

        assertDecimal(500, stockOf(part.Id), 'All stock should be restored');
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static Spare_Part__c createPart(String name, Decimal stock, Decimal reorderLevel) {
        Spare_Part__c part = new Spare_Part__c(
            Name = name,
            SKU__c = 'SKU-' + (++skuCounter),
            Category__c = 'Other',
            Stock_Quantity__c = stock,
            Reorder_Level__c = reorderLevel,
            Unit_Cost__c = UNIT_COST,
            Selling_Price__c = SELLING_PRICE
        );
        insert part;
        return part;
    }

    private static Repair_Order__c createOrder() {
        Contact customer = new Contact(LastName = 'Test Customer ' + (++skuCounter));
        insert customer;

        Repair_Order__c order = new Repair_Order__c(
            Customer__c = customer.Id,
            Device_Type__c = 'Laptop',
            Device_Model__c = 'Dell Latitude 5420',
            Customer_Approval_Status__c = 'Not Required',
            Payment_Status__c = 'Pending',
            Priority__c = 'Medium',
            Service_Mode__c = 'In-Shop',
            Status__c = 'New',
            Estimated_Cost__c = 1000
        );
        insert order;
        return order;
    }

    private static Repair_Part_Usage__c createUsage(Id orderId, Id partId, Decimal quantity) {
        Repair_Part_Usage__c usage = new Repair_Part_Usage__c(
            Repair_Order__c = orderId,
            Spare_Part__c = partId,
            Quantity_Used__c = quantity
        );
        insert usage;
        return usage;
    }

    private static Decimal stockOf(Id partId) {
        return [SELECT Stock_Quantity__c FROM Spare_Part__c WHERE Id = :partId LIMIT 1].Stock_Quantity__c;
    }

    private static List<Restock_Order__c> restockOrdersFor(Id partId) {
        return [
            SELECT Vendor_Name__c, Order_Quantity__c, Unit_Purchase_Price__c, Order_Status__c
            FROM Restock_Order__c
            WHERE Spare_Part__c = :partId
            ORDER BY CreatedDate ASC
        ];
    }

    private static void assertDecimal(Decimal expected, Decimal actual, String message) {
        Assert.isNotNull(actual, message + ' (value was null)');
        Assert.isTrue(expected == actual, message + ' - expected ' + expected + ' but was ' + actual);
    }
}
