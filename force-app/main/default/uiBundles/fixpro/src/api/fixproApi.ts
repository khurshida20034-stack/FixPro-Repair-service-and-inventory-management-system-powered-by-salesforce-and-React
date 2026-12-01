import { createDataSDK } from "@salesforce/platform-sdk";

export const DEMO_ORDER_NUMBER = "FIX-0001";
export const DEMO_CUSTOMER_EMAIL = "demo@fixpro.in";

export type DeviceType = "Laptop" | "Phone" | "Small Electronics";
export type ServiceMode = "In-Shop" | "Home Service";
export type PriorityLevel = "Low" | "Medium" | "High" | "Urgent";
export type ApprovalDecision = "Approved" | "Rejected";

export interface PartLine {
  partName: string | null;
  sku: string | null;
  quantity: number | null;
  unitPrice: number | null;
  lineTotal: number | null;
}

export interface RepairOrderResponse {
  orderNumber: string;
  status: string | null;
  deviceType: string | null;
  deviceModel: string | null;
  issueDescription: string | null;
  serviceMode: string | null;
  serviceAddress: string | null;
  scheduledVisitTime: string | null;
  priority: string | null;
  customerName: string | null;
  customerEmail: string | null;
  customerPhone: string | null;
  technicianName: string | null;
  approvalStatus: string | null;
  estimateApproved: boolean | null;
  estimatedCost: number | null;
  serviceCharge: number | null;
  visitCharge: number | null;
  partsTotal: number | null;
  subtotal: number | null;
  gstAmount: number | null;
  grandTotal: number | null;
  paymentStatus: string | null;
  expectedDeliveryDate: string | null;
  completedDate: string | null;
  warrantyExpiryDate: string | null;
  createdDate: string | null;
  parts: PartLine[];
}

export interface BookingPayload {
  customerName: string;
  email: string;
  phone?: string;
  deviceType: DeviceType;
  deviceModel: string;
  issueDescription?: string;
  serviceMode: ServiceMode;
  serviceAddress?: string;
  scheduledVisitTime?: string;
  priority: PriorityLevel;
}

export class FixProApiError extends Error {
  status: number;
  constructor(message: string, status: number) {
    super(message);
    this.name = "FixProApiError";
    this.status = status;
  }
}

async function callApexRest<T>(path: string, init: RequestInit): Promise<T> {
  const sdk = await createDataSDK();
  if (!sdk.fetch) {
    throw new FixProApiError("Salesforce Data SDK fetch is unavailable.", 500);
  }

  const response = await sdk.fetch(path, {
    ...init,
    headers: {
      Accept: "application/json",
      ...(init.body ? { "Content-Type": "application/json" } : {}),
      ...(init.headers ?? {}),
    },
  });

  const rawText = await response.text();
  let parsed: unknown = null;
  if (rawText) {
    try {
      parsed = JSON.parse(rawText);
    } catch {
      parsed = null;
    }
  }

  if (!response.ok) {
    let message = `Request failed (${response.status})`;
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed) && "error" in parsed) {
      message = String((parsed as { error: unknown }).error);
    } else if (
      Array.isArray(parsed) &&
      parsed.length > 0 &&
      typeof parsed[0] === "object" &&
      parsed[0] !== null &&
      "message" in parsed[0]
    ) {
      message = String((parsed[0] as { message: unknown }).message);
    }
    throw new FixProApiError(message, response.status);
  }

  return parsed as T;
}

export async function trackRepairOrder(
  orderNumber: string,
  email: string,
): Promise<RepairOrderResponse> {
  const cleanOrder = encodeURIComponent(orderNumber.trim());
  const cleanEmail = encodeURIComponent(email.trim());
  return callApexRest<RepairOrderResponse>(
    `/services/apexrest/fixpro/v1/orders/${cleanOrder}?email=${cleanEmail}`,
    { method: "GET" },
  );
}

export async function createRepairBooking(
  payload: BookingPayload,
): Promise<RepairOrderResponse> {
  return callApexRest<RepairOrderResponse>("/services/apexrest/fixpro/v1/orders", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export async function submitEstimateDecision(
  orderNumber: string,
  email: string,
  decision: ApprovalDecision,
): Promise<RepairOrderResponse> {
  const cleanOrder = encodeURIComponent(orderNumber.trim());
  return callApexRest<RepairOrderResponse>(`/services/apexrest/fixpro/v1/orders/${cleanOrder}`, {
    method: "PATCH",
    body: JSON.stringify({ email: email.trim(), decision }),
  });
}

export function formatINR(amount: number | null | undefined): string {
  const safeAmount = typeof amount === "number" && !Number.isNaN(amount) ? amount : 0;
  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: 2,
  }).format(safeAmount);
}

export function formatDate(value: string | null | undefined): string {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return new Intl.DateTimeFormat("en-IN", {
    day: "2-digit",
    month: "short",
    year: "numeric",
  }).format(date);
}

export function formatDateTime(value: string | null | undefined): string {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return new Intl.DateTimeFormat("en-IN", {
    day: "2-digit",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  }).format(date);
}