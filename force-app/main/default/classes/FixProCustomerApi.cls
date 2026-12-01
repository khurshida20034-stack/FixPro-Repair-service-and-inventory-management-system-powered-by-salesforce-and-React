/**
 * Custom Apex REST API for the public FixPro Experience Cloud React portal.
 *
 * Endpoints under /services/apexrest/fixpro/v1/orders/*:
 * - GET   /fixpro/v1/orders/{orderNumber}?email={email}  -> Track order & itemized parts
 * - POST  /fixpro/v1/orders                              -> Book a new repair order
 * - PATCH /fixpro/v1/orders/{orderNumber}                -> Approve or reject a pending estimate
 */
@RestResource(urlMapping='/fixpro/v1/orders/*')
global with sharing class FixProCustomerApi {

    private static final Set<String> VALID_DEVICE_TYPES = new Set<String>{ 'Laptop', 'Phone', 'Small Electronics' };
    private static final Set<String> VALID_SERVICE_MODES = new Set<String>{ 'In-Shop', 'Home Service' };
    private static final Set<String> VALID_PRIORITIES = new Set<String>{ 'Low', 'Medium', 'High', 'Urgent' };
    private static final Set<String> VALID_DECISIONS = new Set<String>{ 'Approved', 'Rejected' };

    @HttpGet
    global static void getOrder() {
        RestRequest req = RestContext.request;
        String orderNumber = extractOrderNumber(req.requestURI);
        String email = req.params != null ? trimOrNull(req.params.get('email')) : null;

        if (String.isBlank(orderNumber) || String.isBlank(email)) {
            writeError(400, 'Both orderNumber in the URL and email query parameter are required.');
            return;
        }

        PortalDataAccess db = new PortalDataAccess();
        Repair_Order__c order = db.findOrderByNumberAndEmail(orderNumber, email);
        if (order == null) {
            writeError(404, 'No repair order matched that order number and email address.');
            return;
        }

        List<Repair_Part_Usage__c> parts = db.findPartUsages(order.Id);
        writeJson(200, buildOrderResponse(order, parts));
    }

    @HttpPost
    global static void createOrder() {
        BookingRequest payload;
        try {
            String rawBody = RestContext.request.requestBody != null
                ? RestContext.request.requestBody.toString()
                : '';
            if (String.isBlank(rawBody)) {
                writeError(400, 'Request body is required.');
                return;
            }
            payload = (BookingRequest) JSON.deserialize(rawBody, BookingRequest.class);
        } catch (Exception e) {
            writeError(400, 'Invalid JSON request body.');
            return;
        }

        String validationError = validateBooking(payload);
        if (validationError != null) {
            writeError(400, validationError);
            return;
        }

        Datetime visitTime = null;
        if (String.isNotBlank(payload.scheduledVisitTime)) {
            try {
                visitTime = parseIsoDatetime(payload.scheduledVisitTime.trim());
            } catch (Exception e) {
                writeError(400, 'scheduledVisitTime must be a valid ISO-8601 date-time (e.g. 2026-12-05T10:30:00Z).');
                return;
            }
        }

        PortalDataAccess db = new PortalDataAccess();
        try {
            Contact customer = db.findOrCreateCustomer(
                trimOrNull(payload.customerName),
                trimOrNull(payload.email),
                trimOrNull(payload.phone)
            );

            String priority = String.isNotBlank(payload.priority) ? payload.priority.trim() : 'Medium';
            Repair_Order__c newOrder = new Repair_Order__c(
                Customer__c = customer.Id,
                Device_Type__c = payload.deviceType.trim(),
                Device_Model__c = payload.deviceModel.trim(),
                Issue_Description__c = trimOrNull(payload.issueDescription),
                Service_Mode__c = payload.serviceMode.trim(),
                Service_Address__c = trimOrNull(payload.serviceAddress),
                Scheduled_Visit_Time__c = visitTime,
                Priority__c = priority,
                Status__c = 'New',
                Payment_Status__c = 'Pending',
                Customer_Approval_Status__c = 'Not Required',
                Estimate_Approved__c = false
            );

            Id orderId = db.insertOrder(newOrder);
            Repair_Order__c saved = db.findOrderById(orderId);
            writeJson(201, buildOrderResponse(saved, new List<Repair_Part_Usage__c>()));
        } catch (DmlException e) {
            writeError(400, e.getDmlMessage(0));
        }
    }

    @HttpPatch
    global static void respondToEstimate() {
        String orderNumber = extractOrderNumber(RestContext.request.requestURI);
        if (String.isBlank(orderNumber)) {
            writeError(400, 'orderNumber is required in the URL.');
            return;
        }

        ApprovalRequest payload;
        try {
            String rawBody = RestContext.request.requestBody != null
                ? RestContext.request.requestBody.toString()
                : '';
            if (String.isBlank(rawBody)) {
                writeError(400, 'Request body is required.');
                return;
            }
            payload = (ApprovalRequest) JSON.deserialize(rawBody, ApprovalRequest.class);
        } catch (Exception e) {
            writeError(400, 'Invalid JSON request body.');
            return;
        }

        String email = trimOrNull(payload.email);
        String decision = trimOrNull(payload.decision);
        if (String.isBlank(email) || String.isBlank(decision)) {
            writeError(400, 'email and decision (Approved or Rejected) are required.');
            return;
        }
        if (!VALID_DECISIONS.contains(decision)) {
            writeError(400, 'decision must be either Approved or Rejected.');
            return;
        }

        PortalDataAccess db = new PortalDataAccess();
        Repair_Order__c order = db.findOrderByNumberAndEmail(orderNumber, email);
        if (order == null) {
            writeError(404, 'No repair order matched that order number and email address.');
            return;
        }
        if (order.Customer_Approval_Status__c != 'Pending') {
            writeError(409, 'This repair order does not have a pending estimate awaiting customer approval.');
            return;
        }

        try {
            db.updateOrderApproval(order.Id, decision);
            Repair_Order__c updated = db.findOrderById(order.Id);
            List<Repair_Part_Usage__c> parts = db.findPartUsages(order.Id);
            writeJson(200, buildOrderResponse(updated, parts));
        } catch (DmlException e) {
            writeError(400, e.getDmlMessage(0));
        }
    }

    // ------------------------------------------------------------------
    // Validation & Formatting Helpers
    // ------------------------------------------------------------------

    private static String validateBooking(BookingRequest payload) {
        if (payload == null) {
            return 'Request payload is required.';
        }
        if (String.isBlank(payload.customerName) || String.isBlank(payload.email)) {
            return 'customerName and email are required.';
        }
        if (!payload.email.trim().contains('@')) {
            return 'Please provide a valid email address.';
        }
        if (String.isBlank(payload.deviceType) || !VALID_DEVICE_TYPES.contains(payload.deviceType.trim())) {
            return 'deviceType must be Laptop, Phone, or Small Electronics.';
        }
        if (String.isBlank(payload.deviceModel)) {
            return 'deviceModel is required.';
        }
        if (String.isBlank(payload.serviceMode) || !VALID_SERVICE_MODES.contains(payload.serviceMode.trim())) {
            return 'serviceMode must be In-Shop or Home Service.';
        }
        if (String.isNotBlank(payload.priority) && !VALID_PRIORITIES.contains(payload.priority.trim())) {
            return 'priority must be Low, Medium, High, or Urgent.';
        }
        if (payload.serviceMode.trim() == 'Home Service') {
            if (String.isBlank(payload.serviceAddress) || String.isBlank(payload.scheduledVisitTime)) {
                return 'serviceAddress and scheduledVisitTime are required for Home Service bookings.';
            }
        }
        return null;
    }

    private static String extractOrderNumber(String requestUri) {
        if (String.isBlank(requestUri)) {
            return null;
        }
        String normalized = requestUri.endsWith('/')
            ? requestUri.substring(0, requestUri.length() - 1)
            : requestUri;
        Integer marker = normalized.indexOf('/orders/');
        if (marker == -1) {
            return null;
        }
        String segment = normalized.substring(marker + '/orders/'.length()).trim();
        return String.isBlank(segment) ? null : EncodingUtil.urlDecode(segment, 'UTF-8');
    }

    private static Datetime parseIsoDatetime(String isoString) {
        return (Datetime) JSON.deserialize('"' + isoString + '"', Datetime.class);
    }

    private static String trimOrNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    private static OrderResponse buildOrderResponse(Repair_Order__c order, List<Repair_Part_Usage__c> usages) {
        OrderResponse res = new OrderResponse();
        res.orderNumber = order.Name;
        res.status = order.Status__c;
        res.deviceType = order.Device_Type__c;
        res.deviceModel = order.Device_Model__c;
        res.issueDescription = order.Issue_Description__c;
        res.serviceMode = order.Service_Mode__c;
        res.serviceAddress = order.Service_Address__c;
        res.scheduledVisitTime = order.Scheduled_Visit_Time__c;
        res.priority = order.Priority__c;
        res.customerName = buildFullName(order.Customer__r?.FirstName, order.Customer__r?.LastName);
        res.customerEmail = order.Customer__r?.Email;
        res.customerPhone = order.Customer__r?.Phone;
        res.technicianName = order.Technician__r?.Name;
        res.approvalStatus = order.Customer_Approval_Status__c;
        res.estimateApproved = order.Estimate_Approved__c;
        res.estimatedCost = order.Estimated_Cost__c;
        res.serviceCharge = order.Service_Charge__c;
        res.visitCharge = order.Visit_Charge__c;
        res.partsTotal = order.Parts_Total__c;
        res.subtotal = order.Subtotal__c;
        res.gstAmount = order.GST_Amount__c;
        res.grandTotal = order.Grand_Total__c;
        res.paymentStatus = order.Payment_Status__c;
        res.expectedDeliveryDate = order.Expected_Delivery_Date__c;
        res.completedDate = order.Completed_Date__c;
        res.warrantyExpiryDate = order.Warranty_Expiry_Date__c;
        res.createdDate = order.CreatedDate;

        res.parts = new List<PartLine>();
        for (Repair_Part_Usage__c usage : usages) {
            PartLine line = new PartLine();
            line.partName = usage.Spare_Part__r?.Name;
            line.sku = usage.Spare_Part__r?.SKU__c;
            line.quantity = usage.Quantity_Used__c;
            line.unitPrice = usage.Unit_Price__c;
            line.lineTotal = usage.Line_Total__c;
            res.parts.add(line);
        }
        return res;
    }

    private static String buildFullName(String firstName, String lastName) {
        if (String.isBlank(firstName)) {
            return lastName;
        }
        if (String.isBlank(lastName)) {
            return firstName;
        }
        return firstName + ' ' + lastName;
    }

    private static void writeJson(Integer statusCode, Object body) {
        RestResponse res = RestContext.response;
        res.statusCode = statusCode;
        res.addHeader('Content-Type', 'application/json');
        res.responseBody = Blob.valueOf(JSON.serialize(body));
    }

    private static void writeError(Integer statusCode, String message) {
        writeJson(statusCode, new Map<String, String>{ 'error' => message });
    }

    // ------------------------------------------------------------------
    // DTOs
    // ------------------------------------------------------------------

    global class BookingRequest {
        public String customerName;
        public String email;
        public String phone;
        public String deviceType;
        public String deviceModel;
        public String issueDescription;
        public String serviceMode;
        public String serviceAddress;
        public String scheduledVisitTime;
        public String priority;
    }

    global class ApprovalRequest {
        public String email;
        public String decision;
    }

    global class OrderResponse {
        public String orderNumber;
        public String status;
        public String deviceType;
        public String deviceModel;
        public String issueDescription;
        public String serviceMode;
        public String serviceAddress;
        public Datetime scheduledVisitTime;
        public String priority;
        public String customerName;
        public String customerEmail;
        public String customerPhone;
        public String technicianName;
        public String approvalStatus;
        public Boolean estimateApproved;
        public Decimal estimatedCost;
        public Decimal serviceCharge;
        public Decimal visitCharge;
        public Decimal partsTotal;
        public Decimal subtotal;
        public Decimal gstAmount;
        public Decimal grandTotal;
        public String paymentStatus;
        public Date expectedDeliveryDate;
        public Date completedDate;
        public Date warrantyExpiryDate;
        public Datetime createdDate;
        public List<PartLine> parts;
    }

    global class PartLine {
        public String partName;
        public String sku;
        public Decimal quantity;
        public Decimal unitPrice;
        public Decimal lineTotal;
    }

    // ------------------------------------------------------------------
    // Controlled System-Mode Data Access (for Experience Cloud Guest User)
    // ------------------------------------------------------------------

    private without sharing class PortalDataAccess {

        Repair_Order__c findOrderByNumberAndEmail(String orderNumber, String email) {
            List<Repair_Order__c> matches = [
                SELECT Id, Name, Status__c, Device_Type__c, Device_Model__c, Issue_Description__c,
                    Service_Mode__c, Service_Address__c, Scheduled_Visit_Time__c, Priority__c,
                    Customer__r.FirstName, Customer__r.LastName, Customer__r.Email, Customer__r.Phone,
                    Technician__r.Name, Customer_Approval_Status__c, Estimate_Approved__c,
                    Estimated_Cost__c, Service_Charge__c, Visit_Charge__c, Parts_Total__c,
                    Subtotal__c, GST_Amount__c, Grand_Total__c, Payment_Status__c,
                    Expected_Delivery_Date__c, Completed_Date__c, Warranty_Expiry_Date__c, CreatedDate
                FROM Repair_Order__c
                WHERE Name = :orderNumber
                AND Customer__r.Email = :email
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return matches.isEmpty() ? null : matches[0];
        }

        Repair_Order__c findOrderById(Id orderId) {
            return [
                SELECT Id, Name, Status__c, Device_Type__c, Device_Model__c, Issue_Description__c,
                    Service_Mode__c, Service_Address__c, Scheduled_Visit_Time__c, Priority__c,
                    Customer__r.FirstName, Customer__r.LastName, Customer__r.Email, Customer__r.Phone,
                    Technician__r.Name, Customer_Approval_Status__c, Estimate_Approved__c,
                    Estimated_Cost__c, Service_Charge__c, Visit_Charge__c, Parts_Total__c,
                    Subtotal__c, GST_Amount__c, Grand_Total__c, Payment_Status__c,
                    Expected_Delivery_Date__c, Completed_Date__c, Warranty_Expiry_Date__c, CreatedDate
                FROM Repair_Order__c
                WHERE Id = :orderId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
        }

        List<Repair_Part_Usage__c> findPartUsages(Id orderId) {
            return [
                SELECT Id, Spare_Part__r.Name, Spare_Part__r.SKU__c,
                    Quantity_Used__c, Unit_Price__c, Line_Total__c
                FROM Repair_Part_Usage__c
                WHERE Repair_Order__c = :orderId
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC
            ];
        }

        Contact findOrCreateCustomer(String fullName, String email, String phone) {
            List<Contact> existing = [
                SELECT Id, FirstName, LastName, Email, Phone
                FROM Contact
                WHERE Email = :email
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC
                LIMIT 1
            ];
            if (!existing.isEmpty()) {
                return existing[0];
            }

            Integer spaceIdx = fullName.indexOf(' ');
            String firstName = spaceIdx > 0 ? fullName.substring(0, spaceIdx).trim() : null;
            String lastName = spaceIdx > 0 ? fullName.substring(spaceIdx + 1).trim() : fullName;

            Contact created = new Contact(
                FirstName = firstName,
                LastName = lastName,
                Email = email,
                Phone = phone
            );
            Database.insert(created, AccessLevel.SYSTEM_MODE);
            return created;
        }

        Id insertOrder(Repair_Order__c order) {
            Database.insert(order, AccessLevel.SYSTEM_MODE);
            return order.Id;
        }

        void updateOrderApproval(Id orderId, String decision) {
            Repair_Order__c patchRecord = new Repair_Order__c(
                Id = orderId,
                Customer_Approval_Status__c = decision,
                Estimate_Approved__c = (decision == 'Approved')
            );
            Database.update(patchRecord, AccessLevel.SYSTEM_MODE);
        }
    }
}
