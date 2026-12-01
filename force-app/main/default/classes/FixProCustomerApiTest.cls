@IsTest
private class FixProCustomerApiTest {

    private static Integer counter = 0;

    // ------------------------------------------------------------------
    // GET tests
    // ------------------------------------------------------------------

    @IsTest
    static void getOrderReturnsDetailsAndPartsForMatchingEmail() {
        Contact customer = new Contact(
            FirstName = 'Aarav',
            LastName = 'Sharma',
            Email = 'aarav.sharma@fixpro.test',
            Phone = '9876543210'
        );
        insert customer;

        Spare_Part__c part = new Spare_Part__c(
            Name = 'Laptop Battery 65Wh',
            SKU__c = 'API-SKU-' + (++counter),
            Category__c = 'Other',
            Stock_Quantity__c = 10,
            Reorder_Level__c = 2,
            Unit_Cost__c = 1200,
            Selling_Price__c = 2000
        );
        insert part;

        Repair_Order__c order = new Repair_Order__c(
            Customer__c = customer.Id,
            Device_Type__c = 'Laptop',
            Device_Model__c = 'MacBook Air M2',
            Issue_Description__c = 'Battery drains quickly',
            Customer_Approval_Status__c = 'Pending',
            Payment_Status__c = 'Pending',
            Priority__c = 'High',
            Service_Mode__c = 'In-Shop',
            Status__c = 'New',
            Estimated_Cost__c = 2500
        );
        insert order;

        insert new Repair_Part_Usage__c(
            Repair_Order__c = order.Id,
            Spare_Part__c = part.Id,
            Quantity_Used__c = 1
        );

        String orderNumber = [SELECT Name FROM Repair_Order__c WHERE Id = :order.Id].Name;
        setupRequest('GET', '/services/apexrest/fixpro/v1/orders/' + orderNumber, null,
            new Map<String, String>{ 'email' => 'AARAV.SHARMA@fixpro.test' });

        Test.startTest();
        FixProCustomerApi.getOrder();
        Test.stopTest();

        Assert.areEqual(200, RestContext.response.statusCode, 'Matching order and email should return 200');
        FixProCustomerApi.OrderResponse body = (FixProCustomerApi.OrderResponse) JSON.deserialize(
            RestContext.response.responseBody.toString(),
            FixProCustomerApi.OrderResponse.class
        );
        Assert.areEqual(orderNumber, body.orderNumber);
        Assert.areEqual('Aarav Sharma', body.customerName);
        Assert.areEqual('MacBook Air M2', body.deviceModel);
        Assert.areEqual(1, body.parts.size(), 'Should include itemized spare part usage');
        Assert.areEqual('Laptop Battery 65Wh', body.parts[0].partName);
        Assert.areEqual(2000, body.parts[0].unitPrice);
    }

    @IsTest
    static void getOrderHandlesMissingParamsAndWrongEmail() {
        setupRequest('GET', '/services/apexrest/fixpro/v1/orders/', null, new Map<String, String>());
        FixProCustomerApi.getOrder();
        Assert.areEqual(400, RestContext.response.statusCode, 'Missing order number and email should return 400');

        Contact customer = new Contact(LastName = 'Private User', Email = 'real@fixpro.test');
        insert customer;
        Repair_Order__c order = createOrder(customer.Id, 'Pending');
        String orderNumber = [SELECT Name FROM Repair_Order__c WHERE Id = :order.Id].Name;

        setupRequest('GET', '/services/apexrest/fixpro/v1/orders/' + orderNumber, null,
            new Map<String, String>{ 'email' => 'wrong@fixpro.test' });
        Test.startTest();
        FixProCustomerApi.getOrder();
        Test.stopTest();

        Assert.areEqual(404, RestContext.response.statusCode, 'Mismatched email must return 404');
    }

    // ------------------------------------------------------------------
    // POST tests
    // ------------------------------------------------------------------

    @IsTest
    static void postOrderCreatesNewContactAndInShopOrder() {
        Map<String, Object> payload = new Map<String, Object>{
            'customerName' => 'Priya Nair',
            'email' => 'priya.nair@fixpro.test',
            'phone' => '9830011223',
            'deviceType' => 'Phone',
            'deviceModel' => 'Pixel 9',
            'issueDescription' => 'Cracked display',
            'serviceMode' => 'In-Shop',
            'priority' => 'High'
        };
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', JSON.serialize(payload), null);

        Test.startTest();
        FixProCustomerApi.createOrder();
        Test.stopTest();

        Assert.areEqual(201, RestContext.response.statusCode, 'Valid booking should return 201 Created');
        FixProCustomerApi.OrderResponse body = (FixProCustomerApi.OrderResponse) JSON.deserialize(
            RestContext.response.responseBody.toString(),
            FixProCustomerApi.OrderResponse.class
        );
        Assert.isNotNull(body.orderNumber, 'Generated order number should be returned');
        Assert.areEqual('Priya Nair', body.customerName);
        Assert.areEqual('New', body.status);
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'priya.nair@fixpro.test']);
    }

    @IsTest
    static void postOrderReusesExistingContactAndBooksHomeService() {
        Contact existing = new Contact(
            FirstName = 'Rohan',
            LastName = 'Das',
            Email = 'rohan.das@fixpro.test',
            Phone = '9000012345'
        );
        insert existing;

        Map<String, Object> payload = new Map<String, Object>{
            'customerName' => 'Rohan Das',
            'email' => 'rohan.das@fixpro.test',
            'deviceType' => 'Laptop',
            'deviceModel' => 'HP Pavilion 15',
            'issueDescription' => 'Overheating fan',
            'serviceMode' => 'Home Service',
            'serviceAddress' => '22B Park Street, Kolkata',
            'scheduledVisitTime' => '2026-12-10T11:00:00Z'
        };
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', JSON.serialize(payload), null);

        Test.startTest();
        FixProCustomerApi.createOrder();
        Test.stopTest();

        Assert.areEqual(201, RestContext.response.statusCode, 'Valid Home Service booking should return 201');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'rohan.das@fixpro.test'],
            'Should reuse existing Contact rather than creating a duplicate');
        FixProCustomerApi.OrderResponse body = (FixProCustomerApi.OrderResponse) JSON.deserialize(
            RestContext.response.responseBody.toString(),
            FixProCustomerApi.OrderResponse.class
        );
        Assert.areEqual('Home Service', body.serviceMode);
        Assert.areEqual('22B Park Street, Kolkata', body.serviceAddress);
    }

    @IsTest
    static void postOrderValidatesBadPayloads() {
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', '{not-json', null);
        FixProCustomerApi.createOrder();
        Assert.areEqual(400, RestContext.response.statusCode, 'Invalid JSON should return 400');

        Map<String, Object> missingHomeDetails = new Map<String, Object>{
            'customerName' => 'Kiran',
            'email' => 'kiran@fixpro.test',
            'deviceType' => 'Laptop',
            'deviceModel' => 'Dell XPS 13',
            'serviceMode' => 'Home Service'
        };
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', JSON.serialize(missingHomeDetails), null);
        FixProCustomerApi.createOrder();
        Assert.areEqual(400, RestContext.response.statusCode, 'Home Service without address/time should return 400');

        Map<String, Object> badDevice = new Map<String, Object>{
            'customerName' => 'Kiran',
            'email' => 'kiran@fixpro.test',
            'deviceType' => 'Refrigerator',
            'deviceModel' => 'LG',
            'serviceMode' => 'In-Shop'
        };
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', JSON.serialize(badDevice), null);
        FixProCustomerApi.createOrder();
        Assert.areEqual(400, RestContext.response.statusCode, 'Unsupported deviceType should return 400');

        Map<String, Object> badDate = new Map<String, Object>{
            'customerName' => 'Kiran',
            'email' => 'kiran@fixpro.test',
            'deviceType' => 'Laptop',
            'deviceModel' => 'Dell XPS 13',
            'serviceMode' => 'Home Service',
            'serviceAddress' => 'Salt Lake Sector V',
            'scheduledVisitTime' => 'not-a-date'
        };
        setupRequest('POST', '/services/apexrest/fixpro/v1/orders', JSON.serialize(badDate), null);
        FixProCustomerApi.createOrder();
        Assert.areEqual(400, RestContext.response.statusCode, 'Invalid ISO datetime should return 400');
    }

    // ------------------------------------------------------------------
    // PATCH tests
    // ------------------------------------------------------------------

    @IsTest
    static void patchOrderApprovesPendingEstimate() {
        Contact customer = new Contact(LastName = 'Approver', Email = 'approve@fixpro.test');
        insert customer;
        Repair_Order__c order = createOrder(customer.Id, 'Pending');
        String orderNumber = [SELECT Name FROM Repair_Order__c WHERE Id = :order.Id].Name;

        Map<String, Object> payload = new Map<String, Object>{
            'email' => 'approve@fixpro.test',
            'decision' => 'Approved'
        };
        setupRequest('PATCH', '/services/apexrest/fixpro/v1/orders/' + orderNumber, JSON.serialize(payload), null);

        Test.startTest();
        FixProCustomerApi.respondToEstimate();
        Test.stopTest();

        Assert.areEqual(200, RestContext.response.statusCode, 'Approving pending estimate should return 200');
        Repair_Order__c updated = [
            SELECT Customer_Approval_Status__c, Estimate_Approved__c
            FROM Repair_Order__c
            WHERE Id = :order.Id
        ];
        Assert.areEqual('Approved', updated.Customer_Approval_Status__c);
        Assert.isTrue(updated.Estimate_Approved__c);
    }

    @IsTest
    static void patchOrderRejectsPendingEstimate() {
        Contact customer = new Contact(LastName = 'Rejector', Email = 'reject@fixpro.test');
        insert customer;
        Repair_Order__c order = createOrder(customer.Id, 'Pending');
        String orderNumber = [SELECT Name FROM Repair_Order__c WHERE Id = :order.Id].Name;

        Map<String, Object> payload = new Map<String, Object>{
            'email' => 'reject@fixpro.test',
            'decision' => 'Rejected'
        };
        setupRequest('PATCH', '/services/apexrest/fixpro/v1/orders/' + orderNumber, JSON.serialize(payload), null);

        Test.startTest();
        FixProCustomerApi.respondToEstimate();
        Test.stopTest();

        Assert.areEqual(200, RestContext.response.statusCode, 'Rejecting pending estimate should return 200');
        Repair_Order__c updated = [
            SELECT Customer_Approval_Status__c, Estimate_Approved__c
            FROM Repair_Order__c
            WHERE Id = :order.Id
        ];
        Assert.areEqual('Rejected', updated.Customer_Approval_Status__c);
        Assert.isFalse(updated.Estimate_Approved__c);
    }

    @IsTest
    static void patchOrderGuardsInvalidDecisionWrongEmailAndNonPendingOrder() {
        Contact customer = new Contact(LastName = 'Guard', Email = 'guard@fixpro.test');
        insert customer;
        Repair_Order__c order = createOrder(customer.Id, 'Not Required');
        String orderNumber = [SELECT Name FROM Repair_Order__c WHERE Id = :order.Id].Name;

        setupRequest('PATCH', '/services/apexrest/fixpro/v1/orders/' + orderNumber,
            JSON.serialize(new Map<String, Object>{ 'email' => 'guard@fixpro.test', 'decision' => 'Maybe' }), null);
        FixProCustomerApi.respondToEstimate();
        Assert.areEqual(400, RestContext.response.statusCode, 'Invalid decision should return 400');

        setupRequest('PATCH', '/services/apexrest/fixpro/v1/orders/' + orderNumber,
            JSON.serialize(new Map<String, Object>{ 'email' => 'wrong@fixpro.test', 'decision' => 'Approved' }), null);
        FixProCustomerApi.respondToEstimate();
        Assert.areEqual(404, RestContext.response.statusCode, 'Wrong email should return 404');

        setupRequest('PATCH', '/services/apexrest/fixpro/v1/orders/' + orderNumber,
            JSON.serialize(new Map<String, Object>{ 'email' => 'guard@fixpro.test', 'decision' => 'Approved' }), null);
        FixProCustomerApi.respondToEstimate();
        Assert.areEqual(409, RestContext.response.statusCode, 'Order without Pending approval should return 409');
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static void setupRequest(String httpMethod, String uri, String body, Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.httpMethod = httpMethod;
        req.requestURI = uri;
        if (body != null) {
            req.requestBody = Blob.valueOf(body);
        }
        if (params != null) {
            for (String key : params.keySet()) {
                req.addParameter(key, params.get(key));
            }
        }
        RestContext.request = req;
        RestContext.response = new RestResponse();
    }

    private static Repair_Order__c createOrder(Id customerId, String approvalStatus) {
        Repair_Order__c ro = new Repair_Order__c(
            Customer__c = customerId,
            Device_Type__c = 'Laptop',
            Device_Model__c = 'Lenovo ThinkPad T14',
            Customer_Approval_Status__c = approvalStatus,
            Payment_Status__c = 'Pending',
            Priority__c = 'Medium',
            Service_Mode__c = 'In-Shop',
            Status__c = 'New',
            Estimated_Cost__c = 1500
        );
        insert ro;
        return ro;
    }
}
