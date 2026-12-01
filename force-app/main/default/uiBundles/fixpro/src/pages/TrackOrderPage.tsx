import { useEffect, useState, type FormEvent } from "react";
import { Link, useSearchParams } from "react-router";
import {
  AlertCircle,
  Calendar,
  CheckCircle2,
  Copy,
  Loader2,
  MapPin,
  Package,
  RefreshCw,
  Search,
  ShieldCheck,
  User,
  Wrench,
  XCircle,
} from "lucide-react";
import { toast } from "sonner";
import {
  DEMO_CUSTOMER_EMAIL,
  DEMO_ORDER_NUMBER,
  FixProApiError,
  formatDate,
  formatDateTime,
  formatINR,
  submitEstimateDecision,
  trackRepairOrder,
  type ApprovalDecision,
  type RepairOrderResponse,
} from "../api/fixproApi";

const PROGRESS_STEPS = ["New", "Diagnosing", "In Progress", "Completed", "Delivered"];

function getStepIndex(status: string | null): number {
  if (!status) return 0;
  const normalized = status.toLowerCase();
  if (normalized.includes("deliver")) return 4;
  if (normalized.includes("complet") || normalized.includes("ready")) return 3;
  if (normalized.includes("progress") || normalized.includes("repair")) return 2;
  if (normalized.includes("diagnos") || normalized.includes("await") || normalized.includes("estimat")) return 1;
  return 0;
}

function getStatusBadgeClass(status: string | null): string {
  const s = (status ?? "").toLowerCase();
  if (s.includes("cancel") || s.includes("reject")) return "bg-red-50 text-red-700 border-red-200";
  if (s.includes("complet") || s.includes("deliver") || s.includes("approv") || s.includes("paid")) {
    return "bg-emerald-50 text-emerald-700 border-emerald-200";
  }
  if (s.includes("pending") || s.includes("await") || s.includes("high") || s.includes("urgent")) {
    return "bg-amber-50 text-amber-700 border-amber-200";
  }
  return "bg-blue-50 text-blue-700 border-blue-200";
}

export default function TrackOrderPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [orderInput, setOrderInput] = useState(searchParams.get("order") ?? "");
  const [emailInput, setEmailInput] = useState(searchParams.get("email") ?? "");

  const [order, setOrder] = useState<RepairOrderResponse | null>(null);
  const [loading, setLoading] = useState(false);
  const [submittingDecision, setSubmittingDecision] = useState<ApprovalDecision | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function fetchOrder(orderNo: string, email: string) {
    setLoading(true);
    setError(null);
    try {
      const data = await trackRepairOrder(orderNo, email);
      setOrder(data);
    } catch (err) {
      setOrder(null);
      const message =
        err instanceof FixProApiError
          ? err.message
          : "Unable to fetch repair order. Please verify your order number and email.";
      setError(message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    const qOrder = searchParams.get("order");
    const qEmail = searchParams.get("email");
    if (qOrder && qEmail) {
      setOrderInput(qOrder);
      setEmailInput(qEmail);
      void fetchOrder(qOrder, qEmail);
    }
  }, [searchParams]);

  function handleSearchSubmit(e: FormEvent) {
    e.preventDefault();
    const cleanOrder = orderInput.trim();
    const cleanEmail = emailInput.trim();
    if (!cleanOrder || !cleanEmail) {
      setError("Please enter both your order number and registered email.");
      return;
    }
    setSearchParams({ order: cleanOrder, email: cleanEmail });
  }

  function handleLoadSample() {
    setOrderInput(DEMO_ORDER_NUMBER);
    setEmailInput(DEMO_CUSTOMER_EMAIL);
    setSearchParams({ order: DEMO_ORDER_NUMBER, email: DEMO_CUSTOMER_EMAIL });
  }

  async function handleEstimateDecision(decision: ApprovalDecision) {
    if (!order || !emailInput.trim()) return;
    setSubmittingDecision(decision);
    try {
      const updated = await submitEstimateDecision(order.orderNumber, emailInput.trim(), decision);
      setOrder(updated);
      toast.success(
        decision === "Approved"
          ? "Estimate approved! Our technician can now proceed with your repair."
          : "Estimate rejected. Our team has been notified.",
      );
    } catch (err) {
      const message =
        err instanceof FixProApiError ? err.message : "Could not submit your decision.";
      toast.error(message);
    } finally {
      setSubmittingDecision(null);
    }
  }

  async function handleCopyOrderNumber() {
    if (!order) return;
    try {
      await navigator.clipboard.writeText(order.orderNumber);
      toast.success(`Copied ${order.orderNumber}`);
    } catch {
      toast.info(`Order number: ${order.orderNumber}`);
    }
  }

  const currentStep = getStepIndex(order?.status ?? null);
  const isCancelled = (order?.status ?? "").toLowerCase().includes("cancel");
  const parts = order?.parts ?? [];

  return (
    <div className="mx-auto max-w-5xl px-4 py-10 sm:px-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
            Track Repair Order
          </h1>
          <p className="mt-1 text-sm text-slate-600">
            Check real-time repair milestones, itemized spare parts, GST billing, and pending
            estimates.
          </p>
        </div>

        <button
          type="button"
          onClick={handleLoadSample}
          className="inline-flex items-center justify-center gap-2 rounded-xl border border-blue-200 bg-blue-50 px-4 py-2 text-xs font-semibold text-blue-700 transition hover:bg-blue-100 cursor-pointer"
        >
          <Search className="h-3.5 w-3.5" />
          <span>Load Sample Order ({DEMO_ORDER_NUMBER})</span>
        </button>
      </div>

      {/* Lookup Form */}
      <form
        onSubmit={handleSearchSubmit}
        className="mt-6 grid gap-3 rounded-2xl border border-slate-200 bg-white p-4 shadow-sm sm:grid-cols-12 sm:p-5"
      >
        <div className="sm:col-span-4">
          <label
            htmlFor="track-order"
            className="block text-xs font-semibold uppercase tracking-wide text-slate-600"
          >
            Order Number
          </label>
          <input
            id="track-order"
            type="text"
            required
            placeholder={`e.g. ${DEMO_ORDER_NUMBER}`}
            value={orderInput}
            onChange={(e) => setOrderInput(e.target.value)}
            className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
          />
        </div>

        <div className="sm:col-span-5">
          <label
            htmlFor="track-email"
            className="block text-xs font-semibold uppercase tracking-wide text-slate-600"
          >
            Registered Email
          </label>
          <input
            id="track-email"
            type="email"
            required
            placeholder="customer@example.com"
            value={emailInput}
            onChange={(e) => setEmailInput(e.target.value)}
            className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
          />
        </div>

        <div className="flex items-end sm:col-span-3">
          <button
            type="submit"
            disabled={loading}
            className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-slate-900 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-slate-800 disabled:opacity-60 cursor-pointer"
          >
            {loading ? <Loader2 className="h-4 w-4 animate-spin" /> : <Search className="h-4 w-4" />}
            <span>{loading ? "Checking..." : "Track Order"}</span>
          </button>
        </div>
      </form>

      {/* Error State */}
      {error && (
        <div className="mt-6 flex items-start gap-3 rounded-2xl border border-red-200 bg-red-50 p-4 text-sm text-red-800">
          <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-red-600" />
          <div>
            <p className="font-semibold">Order lookup failed</p>
            <p className="mt-0.5 text-red-700">{error}</p>
          </div>
        </div>
      )}

      {/* Order Details */}
      {order && !loading && (
        <div className="mt-8 space-y-6">
          {/* Estimate Approval Action Banner */}
          {order.approvalStatus === "Pending" && (
            <div className="rounded-2xl border-2 border-amber-300 bg-amber-50 p-5 shadow-sm">
              <div className="flex flex-col justify-between gap-4 md:flex-row md:items-center">
                <div>
                  <span className="inline-flex items-center gap-1.5 rounded-full bg-amber-200/80 px-2.5 py-0.5 text-xs font-semibold text-amber-900">
                    <AlertCircle className="h-3.5 w-3.5" />
                    Action Required
                  </span>
                  <h2 className="mt-2 text-lg font-bold text-slate-900">
                    Approve Repair Estimate ({formatINR(order.estimatedCost ?? order.grandTotal)})
                  </h2>
                  <p className="mt-1 text-sm text-slate-700">
                    Review the spare parts and cost breakdown below. Approving lets our technician
                    proceed right away.
                  </p>
                </div>

                <div className="flex flex-wrap items-center gap-2.5">
                  <button
                    type="button"
                    disabled={submittingDecision !== null}
                    onClick={() => void handleEstimateDecision("Approved")}
                    className="inline-flex items-center gap-2 rounded-xl bg-emerald-600 px-4 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-emerald-700 disabled:opacity-60 cursor-pointer"
                  >
                    {submittingDecision === "Approved" ? (
                      <Loader2 className="h-4 w-4 animate-spin" />
                    ) : (
                      <CheckCircle2 className="h-4 w-4" />
                    )}
                    <span>Approve Estimate</span>
                  </button>

                  <button
                    type="button"
                    disabled={submittingDecision !== null}
                    onClick={() => void handleEstimateDecision("Rejected")}
                    className="inline-flex items-center gap-2 rounded-xl border border-red-300 bg-white px-4 py-2.5 text-sm font-semibold text-red-700 transition hover:bg-red-50 disabled:opacity-60 cursor-pointer"
                  >
                    {submittingDecision === "Rejected" ? (
                      <Loader2 className="h-4 w-4 animate-spin" />
                    ) : (
                      <XCircle className="h-4 w-4" />
                    )}
                    <span>Reject</span>
                  </button>
                </div>
              </div>
            </div>
          )}

          {/* Header Summary Card */}
          <div className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm">
            <div className="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-5">
              <div>
                <div className="flex flex-wrap items-center gap-2.5">
                  <h2 className="text-2xl font-bold text-slate-900">{order.orderNumber}</h2>
                  <button
                    type="button"
                    onClick={() => void handleCopyOrderNumber()}
                    title="Copy order number"
                    className="rounded-lg border border-slate-200 p-1.5 text-slate-500 transition hover:bg-slate-100 hover:text-slate-800 cursor-pointer"
                  >
                    <Copy className="h-3.5 w-3.5" />
                  </button>
                  <span
                    className={`rounded-full border px-3 py-0.5 text-xs font-semibold ${getStatusBadgeClass(order.status)}`}
                  >
                    {order.status ?? "New"}
                  </span>
                  {order.priority && (
                    <span
                      className={`rounded-full border px-2.5 py-0.5 text-xs font-medium ${getStatusBadgeClass(order.priority)}`}
                    >
                      {order.priority} Priority
                    </span>
                  )}
                </div>
                <p className="mt-1.5 text-sm text-slate-600">
                  {order.deviceType} &bull;{" "}
                  <span className="font-semibold text-slate-900">{order.deviceModel}</span> &bull;{" "}
                  Booked {formatDateTime(order.createdDate)}
                </p>
              </div>

              <button
                type="button"
                onClick={() => void fetchOrder(order.orderNumber, emailInput.trim())}
                className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 px-3 py-2 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 cursor-pointer"
              >
                <RefreshCw className="h-3.5 w-3.5" />
                <span>Refresh</span>
              </button>
            </div>

            {/* Progress Tracker */}
            {!isCancelled && (
              <div className="mt-6">
                <div className="grid grid-cols-5 gap-2">
                  {PROGRESS_STEPS.map((label, idx) => {
                    const completed = idx <= currentStep;
                    return (
                      <div key={label} className="flex flex-col items-center text-center">
                        <div
                          className={`h-2 w-full rounded-full ${
                            completed ? "bg-blue-600" : "bg-slate-200"
                          }`}
                        />
                        <span
                          className={`mt-2 text-xs font-medium ${
                            completed ? "text-slate-900" : "text-slate-400"
                          }`}
                        >
                          {label}
                        </span>
                      </div>
                    );
                  })}
                </div>
              </div>
            )}

            {/* Metadata Grid */}
            <div className="mt-6 grid gap-4 border-t border-slate-100 pt-5 sm:grid-cols-2 lg:grid-cols-4">
              <div className="flex items-start gap-2.5">
                <User className="mt-0.5 h-4 w-4 text-slate-400" />
                <div>
                  <p className="text-xs text-slate-500">Customer</p>
                  <p className="text-sm font-semibold text-slate-900">{order.customerName ?? "—"}</p>
                  <p className="text-xs text-slate-500">{order.customerPhone ?? order.customerEmail}</p>
                </div>
              </div>

              <div className="flex items-start gap-2.5">
                <Wrench className="mt-0.5 h-4 w-4 text-slate-400" />
                <div>
                  <p className="text-xs text-slate-500">Assigned Technician</p>
                  <p className="text-sm font-semibold text-slate-900">
                    {order.technicianName ?? "Assigning soon"}
                  </p>
                  <p className="text-xs text-slate-500">Mode: {order.serviceMode ?? "In-Shop"}</p>
                </div>
              </div>

              <div className="flex items-start gap-2.5">
                <Calendar className="mt-0.5 h-4 w-4 text-slate-400" />
                <div>
                  <p className="text-xs text-slate-500">Schedule / Delivery</p>
                  <p className="text-sm font-semibold text-slate-900">
                    {order.expectedDeliveryDate
                      ? formatDate(order.expectedDeliveryDate)
                      : order.scheduledVisitTime
                        ? formatDateTime(order.scheduledVisitTime)
                        : "Pending diagnosis"}
                  </p>
                  <p className="text-xs text-slate-500">
                    Estimate:{" "}
                    <span className="font-medium text-slate-700">
                      {order.approvalStatus ?? "Not Required"}
                    </span>
                  </p>
                </div>
              </div>

              <div className="flex items-start gap-2.5">
                <ShieldCheck className="mt-0.5 h-4 w-4 text-slate-400" />
                <div>
                  <p className="text-xs text-slate-500">Payment &amp; Warranty</p>
                  <p className="text-sm font-semibold text-slate-900">
                    {order.paymentStatus ?? "Pending"}
                  </p>
                  <p className="text-xs text-slate-500">
                    Warranty till: {formatDate(order.warrantyExpiryDate)}
                  </p>
                </div>
              </div>
            </div>

            {order.issueDescription && (
              <div className="mt-5 rounded-xl bg-slate-50 p-3.5 text-sm text-slate-700">
                <span className="font-semibold text-slate-900">Reported Issue: </span>
                {order.issueDescription}
              </div>
            )}

            {order.serviceMode === "Home Service" && order.serviceAddress && (
              <div className="mt-3 flex items-start gap-2 rounded-xl bg-blue-50/70 p-3.5 text-sm text-slate-700">
                <MapPin className="mt-0.5 h-4 w-4 shrink-0 text-blue-600" />
                <div>
                  <span className="font-semibold text-slate-900">Home Service Address: </span>
                  {order.serviceAddress}
                  {order.scheduledVisitTime && (
                    <span className="ml-2 text-xs font-medium text-blue-700">
                      (Visit: {formatDateTime(order.scheduledVisitTime)})
                    </span>
                  )}
                </div>
              </div>
            )}
          </div>

          {/* Spare Parts & Invoice Breakdown */}
          <div className="grid gap-6 lg:grid-cols-12">
            {/* Parts Table */}
            <div className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm lg:col-span-7">
              <div className="flex items-center gap-2">
                <Package className="h-5 w-5 text-blue-600" />
                <h3 className="text-base font-bold text-slate-900">Itemized Spare Parts</h3>
              </div>

              {parts.length === 0 ? (
                <p className="mt-4 rounded-xl bg-slate-50 p-4 text-sm text-slate-500">
                  No spare parts have been logged for this ticket yet. Once diagnostics are
                  complete, any required parts will appear here.
                </p>
              ) : (
                <div className="mt-4 overflow-x-auto">
                  <table className="w-full text-left text-sm">
                    <thead>
                      <tr className="border-b border-slate-200 text-xs uppercase text-slate-500">
                        <th className="pb-2.5 font-semibold">Part</th>
                        <th className="pb-2.5 text-right font-semibold">Qty</th>
                        <th className="pb-2.5 text-right font-semibold">Unit Price</th>
                        <th className="pb-2.5 text-right font-semibold">Total</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-slate-100">
                      {parts.map((part, index) => (
                        <tr key={`${part.sku ?? part.partName ?? "part"}-${index}`}>
                          <td className="py-3">
                            <p className="font-medium text-slate-900">{part.partName ?? "Spare Part"}</p>
                            {part.sku && <p className="text-xs text-slate-500">SKU: {part.sku}</p>}
                          </td>
                          <td className="py-3 text-right text-slate-700">{part.quantity ?? 1}</td>
                          <td className="py-3 text-right text-slate-700">
                            {formatINR(part.unitPrice)}
                          </td>
                          <td className="py-3 text-right font-semibold text-slate-900">
                            {formatINR(part.lineTotal)}
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </div>

            {/* Billing Summary */}
            <div className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm lg:col-span-5">
              <h3 className="text-base font-bold text-slate-900">Cost &amp; GST Summary</h3>
              <dl className="mt-4 space-y-2.5 text-sm">
                <div className="flex justify-between text-slate-600">
                  <dt>Spare Parts Total</dt>
                  <dd className="font-medium text-slate-900">{formatINR(order.partsTotal)}</dd>
                </div>
                <div className="flex justify-between text-slate-600">
                  <dt>Service Charge</dt>
                  <dd className="font-medium text-slate-900">{formatINR(order.serviceCharge)}</dd>
                </div>
                {(order.visitCharge ?? 0) > 0 && (
                  <div className="flex justify-between text-slate-600">
                    <dt>Home Visit Charge</dt>
                    <dd className="font-medium text-slate-900">{formatINR(order.visitCharge)}</dd>
                  </div>
                )}
                <div className="flex justify-between border-t border-slate-100 pt-2.5 text-slate-600">
                  <dt>Subtotal</dt>
                  <dd className="font-medium text-slate-900">{formatINR(order.subtotal)}</dd>
                </div>
                <div className="flex justify-between text-slate-600">
                  <dt>GST (18%)</dt>
                  <dd className="font-medium text-slate-900">{formatINR(order.gstAmount)}</dd>
                </div>
                <div className="flex justify-between border-t border-slate-200 pt-3 text-base font-bold text-slate-900">
                  <dt>Grand Total</dt>
                  <dd className="text-blue-700">{formatINR(order.grandTotal)}</dd>
                </div>
              </dl>

              {order.estimatedCost !== null && (
                <p className="mt-4 rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-600">
                  Quoted Estimate:{" "}
                  <span className="font-semibold text-slate-900">
                    {formatINR(order.estimatedCost)}
                  </span>
                </p>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Empty Initial Prompt */}
      {!order && !loading && !error && (
        <div className="mt-8 rounded-2xl border border-dashed border-slate-300 bg-white p-10 text-center">
          <Search className="mx-auto h-9 w-9 text-slate-400" />
          <h2 className="mt-3 text-base font-semibold text-slate-900">
            Enter your FixPro order details above
          </h2>
          <p className="mx-auto mt-1 max-w-md text-sm text-slate-500">
            Don&apos;t have an order yet? Book a new repair online or load our live sample ticket to
            explore estimate approvals and GST breakdowns.
          </p>
          <div className="mt-5 flex flex-wrap justify-center gap-3">
            <button
              type="button"
              onClick={handleLoadSample}
              className="rounded-xl bg-blue-600 px-4 py-2 text-sm font-semibold text-white transition hover:bg-blue-700 cursor-pointer"
            >
              Load Sample Order ({DEMO_ORDER_NUMBER})
            </button>
            <Link
              to="/book"
              className="rounded-xl border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-800 transition hover:bg-slate-50"
            >
              Book a New Repair
            </Link>
          </div>
        </div>
      )}
    </div>
  );
}