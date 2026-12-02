# FixPro — Device Repair & Inventory Management Platform

A full-stack **Salesforce + React** device repair, spare-parts inventory, and zero-login customer self-service platform. Built with Salesforce Multi-Framework (`UIBundle`), Experience Cloud, TypeScript, Tailwind CSS, bulkified Apex triggers, and a custom Apex REST API.

---

## Live Demo

* **Public Customer Portal (No Login Required):** [https://khurshida-dev-ed.develop.my.site.com/fixpro](https://khurshida-dev-ed.develop.my.site.com/fixpro)
* **One-Click Test Ticket:** Click **Try Live Demo Order (`FIX-0001`)** on the homepage, or look it up manually on `/track`:
  * **Order Number:** `FIX-0001`
  * **Registered Email:** `demo@fixpro.in`

---

## Key Features

### Customer Self-Service Portal (React + Experience Cloud)
* **Zero-Login Repair Booking (`/book`):** Customers book repairs for Laptops, Phones, or Small Electronics with instant `FIX-XXXX` order generation synced directly to Salesforce CRM.
* **In-Shop & Doorstep Home Service:** Dynamically validates and captures service address and preferred visit date/time when Home Service is selected.
* **Live Order Tracking (`/track`):** Displays a 5-stage repair progress bar (`New` → `Diagnosing` → `In Progress` → `Completed` → `Delivered`), assigned technician details, expected delivery, and warranty expiry.
* **Online Estimate Approval:** Surfaces an interactive **Approve / Reject** banner when an estimate is pending, updating the Salesforce record in real time via `PATCH`.
* **Itemized Parts & GST Billing:** Shows spare part line items, service/visit charges, 18% GST breakdown, and Grand Total formatted in INR (`₹`).

### Salesforce Backend & Automation
* **Inventory & Repair Triggers:** Bulkified Apex triggers manage spare-part usage, stock updates, and automated restock tracking.
* **Declarative Automation:** Combines Before-Save Flows, Validation Rules, and an Approval Process to enforce data integrity and operational workflows.
* **Security-First Guest Architecture:** Public visitors never receive direct SObject permissions; all guest traffic routes through `FixProCustomerApi` scoped by a dedicated `fixpro_Guest_User_Api_Access` Permission Set while keeping internal role-based Permission Sets intact.
* **Automated Test Suite:** Verified with **44/44 passing Apex unit tests** covering triggers, business rules, and REST endpoints (`FixProCustomerApiTest`).

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Frontend** | React 19, TypeScript, Tailwind CSS v4, React Router 8, Vite, Lucide React, Sonner |
| **Salesforce UI Hosting** | Salesforce Multi-Framework (`UIBundle`), `@salesforce/platform-sdk` (`createDataSDK`), Experience Cloud (Digital Experiences) |
| **Backend & API** | Apex REST (`FixProCustomerApi`), Bulkified Apex Triggers, SOQL |
| **Automation & Security** | Before-Save Flows, Validation Rules, Approval Processes, Role-Based & Guest Permission Sets |
| **Tooling** | Salesforce CLI (`sf`), Node.js, Salesforce Code Builder |

---

## Data Model

Built on standard `Contact` records connected to five custom objects:

* **`Repair_Order__c`** — Core repair ticket (`FIX-XXXX`), device details, service mode, status, estimate approval, INR billing, GST, and warranty dates.
* **`Spare_Part__c`** — Inventory catalogue with SKU, category, stock quantity, reorder level, unit cost, and selling price.
* **`Repair_Part_Usage__c`** — Junction object logging spare parts consumed per repair order.
* **`Restock_Order__c`** — Automated/tracked restock requests for low-stock spare parts.
* **`Technician__c`** — Service technicians assigned to repair tickets.

---

## Custom Apex REST API (`FixProCustomerApi`)

All frontend requests use `@salesforce/platform-sdk`'s `createDataSDK().fetch(...)` against Experience Cloud's guest REST endpoint:

| Method | Endpoint | Purpose |
| :--- | :--- | :--- |
| `GET` | `/services/apexrest/fixpro/v1/orders/{orderNumber}?email={email}` | Fetch live order status, itemized spare parts, and GST cost breakdown |
| `POST` | `/services/apexrest/fixpro/v1/orders` | Create/link customer `Contact` and log a new `Repair_Order__c` |
| `PATCH` | `/services/apexrest/fixpro/v1/orders/{orderNumber}` | Submit customer estimate decision (`Approved` or `Rejected`) |

---

## Project Structure

```text
fixflow/
├── force-app/main/default/
│   ├── classes/                    # FixProCustomerApi, trigger handlers & 44 unit tests
│   ├── triggers/                   # Bulkified inventory & repair order triggers
│   ├── objects/                    # Custom objects, fields & validation rules
│   ├── flows/                      # Before-save automation flows
│   ├── approvalProcesses/          # Approval workflows
│   ├── permissionsets/             # Role-based & Guest User API permission sets
│   ├── digitalExperiences/         # Experience Cloud app container config
│   ├── networks/ & sites/          # Public Experience Cloud site metadata
│   └── uiBundles/fixpro/           # React + TypeScript + Tailwind v4 frontend
│       └── src/
│           ├── api/fixproApi.ts
│           ├── components/FixProLayout.tsx
│           ├── pages/FixProHome.tsx
│           ├── pages/TrackOrderPage.tsx
│           ├── pages/BookRepairPage.tsx
│           └── routes.tsx
└── sfdx-project.json
```

---

## Local Build & Salesforce Deployment

### Prerequisites
* Node.js (v22+)
* Salesforce CLI (`sf`) authenticated to a Salesforce org with Digital Experiences and Multi-Framework apps enabled

### Build, Deploy & Publish
```bash
# 1. Install dependencies and build the React UIBundle
cd force-app/main/default/uiBundles/fixpro
npm install
npm run build
cd ../../../../..

# 2. Deploy metadata and UIBundle to the target org
sf project deploy start --source-dir force-app

# 3. Publish the public Experience Cloud site
sf community publish --name fixpro

# 4. Run all Apex unit tests
sf apex run test --test-level RunLocalTests --result-format human --synchronous
```

---

## Author

**Sk Khurshida Banu**

