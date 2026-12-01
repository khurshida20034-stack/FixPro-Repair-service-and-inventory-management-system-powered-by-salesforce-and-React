import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router";
import {
  AlertCircle,
  ArrowRight,
  CheckCircle2,
  Cpu,
  Home,
  Laptop,
  Loader2,
  Smartphone,
  Store,
} from "lucide-react";
import { toast } from "sonner";
import {
  createRepairBooking,
  FixProApiError,
  type BookingPayload,
  type DeviceType,
  type PriorityLevel,
  type RepairOrderResponse,
  type ServiceMode,
} from "../api/fixproApi";

const DEVICE_OPTIONS: { value: DeviceType; label: string; icon: typeof Laptop }[] = [
  { value: "Laptop", label: "Laptop", icon: Laptop },
  { value: "Phone", label: "Phone", icon: Smartphone },
  { value: "Small Electronics", label: "Small Electronics", icon: Cpu },
];

const PRIORITY_OPTIONS: PriorityLevel[] = ["Low", "Medium", "High", "Urgent"];

export default function BookRepairPage() {
  const navigate = useNavigate();

  const [customerName, setCustomerName] = useState("");
  const [email, setEmail] = useState("");
  const [phone, setPhone] = useState("");
  const [deviceType, setDeviceType] = useState<DeviceType>("Laptop");
  const [deviceModel, setDeviceModel] = useState("");
  const [issueDescription, setIssueDescription] = useState("");
  const [serviceMode, setServiceMode] = useState<ServiceMode>("In-Shop");
  const [serviceAddress, setServiceAddress] = useState("");
  const [scheduledVisitTime, setScheduledVisitTime] = useState("");
  const [priority, setPriority] = useState<PriorityLevel>("Medium");

  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [createdOrder, setCreatedOrder] = useState<RepairOrderResponse | null>(null);

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);

    if (serviceMode === "Home Service") {
      if (!serviceAddress.trim() || !scheduledVisitTime.trim()) {
        setError("Service Address and Scheduled Visit Time are required for Home Service bookings.");
        return;
      }
    }

    const payload: BookingPayload = {
      customerName: customerName.trim(),
      email: email.trim(),
      phone: phone.trim() || undefined,
      deviceType,
      deviceModel: deviceModel.trim(),
      issueDescription: issueDescription.trim() || undefined,
      serviceMode,
      priority,
    };

    if (serviceMode === "Home Service") {
      const parsedDate = new Date(scheduledVisitTime);
      if (Number.isNaN(parsedDate.getTime())) {
        setError("Please select a valid visit date and time.");
        return;
      }
      payload.serviceAddress = serviceAddress.trim();
      payload.scheduledVisitTime = parsedDate.toISOString();
    }

    setSubmitting(true);
    try {
      const response = await createRepairBooking(payload);
      setCreatedOrder(response);
      toast.success(`Booking confirmed! Order ${response.orderNumber} created in Salesforce.`);
    } catch (err) {
      const message =
        err instanceof FixProApiError
          ? err.message
          : "Could not submit your booking. Please check your details and try again.";
      setError(message);
    } finally {
      setSubmitting(false);
    }
  }

  if (createdOrder) {
    const trackUrl = `/track?order=${encodeURIComponent(createdOrder.orderNumber)}&email=${encodeURIComponent(email.trim())}`;
    return (
      <div className="mx-auto max-w-2xl px-4 py-14 sm:px-6">
        <div className="rounded-2xl border border-emerald-200 bg-white p-8 text-center shadow-sm">
          <div className="mx-auto flex h-14 w-14 items-center justify-center rounded-full bg-emerald-100 text-emerald-600">
            <CheckCircle2 className="h-8 w-8" />
          </div>
          <h1 className="mt-4 text-2xl font-bold text-slate-900">Repair Booking Confirmed!</h1>
          <p className="mt-2 text-sm text-slate-600">
            Your repair ticket has been logged directly in FixPro Salesforce CRM. Save your order
            number below to track live updates.
          </p>

          <div className="mt-6 rounded-2xl border border-slate-200 bg-slate-50 p-5">
            <p className="text-xs font-semibold uppercase tracking-wide text-slate-500">
              FixPro Order Number
            </p>
            <p className="mt-1 text-3xl font-bold tracking-tight text-blue-700">
              {createdOrder.orderNumber}
            </p>
            <p className="mt-2 text-xs text-slate-600">
              {createdOrder.deviceType} &bull; {createdOrder.deviceModel} &bull;{" "}
              {createdOrder.serviceMode}
            </p>
          </div>

          <div className="mt-7 flex flex-wrap justify-center gap-3">
            <button
              type="button"
              onClick={() => navigate(trackUrl)}
              className="inline-flex items-center gap-2 rounded-xl bg-blue-600 px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-blue-700 cursor-pointer"
            >
              <span>Track This Order Now</span>
              <ArrowRight className="h-4 w-4" />
            </button>

            <button
              type="button"
              onClick={() => {
                setCreatedOrder(null);
                setDeviceModel("");
                setIssueDescription("");
              }}
              className="rounded-xl border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 transition hover:bg-slate-50 cursor-pointer"
            >
              Book Another Device
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-3xl px-4 py-10 sm:px-6">
      <div className="flex items-end justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
            Book a Device Repair
          </h1>
          <p className="mt-1 text-sm text-slate-600">
            No login required. Submit your device issue and get an instant FixPro tracking number.
          </p>
        </div>
        <Link
          to="/track"
          className="hidden text-xs font-semibold text-blue-600 hover:underline sm:inline"
        >
          Already have an order? Track it &rarr;
        </Link>
      </div>

      {error && (
        <div className="mt-5 flex items-start gap-3 rounded-2xl border border-red-200 bg-red-50 p-4 text-sm text-red-800">
          <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-red-600" />
          <p>{error}</p>
        </div>
      )}

      <form
        onSubmit={handleSubmit}
        className="mt-6 space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
      >
        {/* Contact Details */}
        <div>
          <h2 className="text-sm font-bold uppercase tracking-wide text-slate-800">
            1. Customer Details
          </h2>
          <div className="mt-4 grid gap-4 sm:grid-cols-2">
            <div>
              <label htmlFor="book-name" className="block text-xs font-semibold text-slate-700">
                Full Name *
              </label>
              <input
                id="book-name"
                type="text"
                required
                placeholder="e.g. Priya Nair"
                value={customerName}
                onChange={(e) => setCustomerName(e.target.value)}
                className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
              />
            </div>

            <div>
              <label htmlFor="book-email" className="block text-xs font-semibold text-slate-700">
                Email Address *
              </label>
              <input
                id="book-email"
                type="email"
                required
                placeholder="priya@example.com"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
              />
            </div>

            <div className="sm:col-span-2">
              <label htmlFor="book-phone" className="block text-xs font-semibold text-slate-700">
                Phone Number (Optional)
              </label>
              <input
                id="book-phone"
                type="tel"
                placeholder="e.g. 9876543210"
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
              />
            </div>
          </div>
        </div>

        {/* Device Details */}
        <div className="border-t border-slate-100 pt-6">
          <h2 className="text-sm font-bold uppercase tracking-wide text-slate-800">
            2. Device &amp; Issue
          </h2>

          <div className="mt-4 grid grid-cols-3 gap-3">
            {DEVICE_OPTIONS.map((option) => {
              const active = deviceType === option.value;
              const Icon = option.icon;
              return (
                <button
                  key={option.value}
                  type="button"
                  onClick={() => setDeviceType(option.value)}
                  className={`flex flex-col items-center gap-2 rounded-xl border p-3.5 text-xs font-semibold transition cursor-pointer ${
                    active
                      ? "border-blue-600 bg-blue-50 text-blue-700 shadow-sm"
                      : "border-slate-200 bg-white text-slate-700 hover:bg-slate-50"
                  }`}
                >
                  <Icon className="h-5 w-5" />
                  <span>{option.label}</span>
                </button>
              );
            })}
          </div>

          <div className="mt-4 grid gap-4 sm:grid-cols-2">
            <div>
              <label htmlFor="book-model" className="block text-xs font-semibold text-slate-700">
                Device Brand &amp; Model *
              </label>
              <input
                id="book-model"
                type="text"
                required
                placeholder="e.g. MacBook Air M2 / Pixel 9"
                value={deviceModel}
                onChange={(e) => setDeviceModel(e.target.value)}
                className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
              />
            </div>

            <div>
              <label htmlFor="book-priority" className="block text-xs font-semibold text-slate-700">
                Urgency / Priority
              </label>
              <select
                id="book-priority"
                value={priority}
                onChange={(e) => setPriority(e.target.value as PriorityLevel)}
                className="mt-1.5 w-full rounded-xl border border-slate-300 bg-white px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
              >
                {PRIORITY_OPTIONS.map((lvl) => (
                  <option key={lvl} value={lvl}>
                    {lvl}
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="mt-4">
            <label htmlFor="book-issue" className="block text-xs font-semibold text-slate-700">
              Describe the Problem
            </label>
            <textarea
              id="book-issue"
              rows={3}
              placeholder="e.g. Screen flickers intermittently and battery drains within 1 hour..."
              value={issueDescription}
              onChange={(e) => setIssueDescription(e.target.value)}
              className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
            />
          </div>
        </div>

        {/* Service Mode */}
        <div className="border-t border-slate-100 pt-6">
          <h2 className="text-sm font-bold uppercase tracking-wide text-slate-800">
            3. Service Mode
          </h2>

          <div className="mt-4 grid gap-3 sm:grid-cols-2">
            <button
              type="button"
              onClick={() => setServiceMode("In-Shop")}
              className={`flex items-start gap-3 rounded-xl border p-4 text-left transition cursor-pointer ${
                serviceMode === "In-Shop"
                  ? "border-blue-600 bg-blue-50 shadow-sm"
                  : "border-slate-200 hover:bg-slate-50"
              }`}
            >
              <Store
                className={`mt-0.5 h-5 w-5 ${serviceMode === "In-Shop" ? "text-blue-600" : "text-slate-400"}`}
              />
              <div>
                <p className="text-sm font-semibold text-slate-900">In-Shop Drop-Off</p>
                <p className="mt-0.5 text-xs text-slate-600">
                  Zero visit fee. Drop your device at our nearest FixPro service desk.
                </p>
              </div>
            </button>

            <button
              type="button"
              onClick={() => setServiceMode("Home Service")}
              className={`flex items-start gap-3 rounded-xl border p-4 text-left transition cursor-pointer ${
                serviceMode === "Home Service"
                  ? "border-blue-600 bg-blue-50 shadow-sm"
                  : "border-slate-200 hover:bg-slate-50"
              }`}
            >
              <Home
                className={`mt-0.5 h-5 w-5 ${serviceMode === "Home Service" ? "text-blue-600" : "text-slate-400"}`}
              />
              <div>
                <p className="text-sm font-semibold text-slate-900">Doorstep Home Service</p>
                <p className="mt-0.5 text-xs text-slate-600">
                  Technician visits your address at your chosen slot (visit charge applies).
                </p>
              </div>
            </button>
          </div>

          {serviceMode === "Home Service" && (
            <div className="mt-4 grid gap-4 rounded-xl border border-blue-200 bg-blue-50/50 p-4 sm:grid-cols-2">
              <div className="sm:col-span-2">
                <label
                  htmlFor="book-address"
                  className="block text-xs font-semibold text-slate-700"
                >
                  Complete Service Address *
                </label>
                <input
                  id="book-address"
                  type="text"
                  required
                  placeholder="House/Flat No, Street, Area, PIN Code"
                  value={serviceAddress}
                  onChange={(e) => setServiceAddress(e.target.value)}
                  className="mt-1.5 w-full rounded-xl border border-slate-300 bg-white px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
                />
              </div>

              <div className="sm:col-span-2">
                <label htmlFor="book-visit" className="block text-xs font-semibold text-slate-700">
                  Preferred Visit Date &amp; Time *
                </label>
                <input
                  id="book-visit"
                  type="datetime-local"
                  required
                  value={scheduledVisitTime}
                  onChange={(e) => setScheduledVisitTime(e.target.value)}
                  className="mt-1.5 w-full rounded-xl border border-slate-300 bg-white px-3.5 py-2.5 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
                />
              </div>
            </div>
          )}
        </div>

        <button
          type="submit"
          disabled={submitting}
          className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-blue-600 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-blue-700 disabled:opacity-60 cursor-pointer"
        >
          {submitting ? (
            <>
              <Loader2 className="h-4 w-4 animate-spin" />
              <span>Submitting to Salesforce...</span>
            </>
          ) : (
            <>
              <span>Confirm Repair Booking</span>
              <ArrowRight className="h-4 w-4" />
            </>
          )}
        </button>
      </form>
    </div>
  );
}