import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router";
import {
  ArrowRight,
  CalendarPlus,
  CheckCircle2,
  Clock,
  Cpu,
  Laptop,
  Search,
  ShieldCheck,
  Smartphone,
  Sparkles,
} from "lucide-react";
import { DEMO_CUSTOMER_EMAIL, DEMO_ORDER_NUMBER } from "../api/fixproApi";

export default function FixProHome() {
  const navigate = useNavigate();
  const [orderNumber, setOrderNumber] = useState("");
  const [email, setEmail] = useState("");

  function handleQuickTrack(e: FormEvent) {
    e.preventDefault();
    if (!orderNumber.trim() || !email.trim()) return;
    navigate(
      `/track?order=${encodeURIComponent(orderNumber.trim())}&email=${encodeURIComponent(email.trim())}`,
    );
  }

  function handleTrySample() {
    navigate(
      `/track?order=${encodeURIComponent(DEMO_ORDER_NUMBER)}&email=${encodeURIComponent(DEMO_CUSTOMER_EMAIL)}`,
    );
  }

  return (
    <div className="pb-16">
      {/* Hero Section */}
      <section className="border-b border-slate-200 bg-gradient-to-b from-white to-slate-50">
        <div className="mx-auto grid max-w-6xl gap-10 px-4 py-14 sm:px-6 lg:grid-cols-12 lg:items-center lg:py-20">
          <div className="lg:col-span-7">
            <div className="inline-flex items-center gap-2 rounded-full border border-blue-200 bg-blue-50 px-3 py-1 text-xs font-semibold text-blue-700">
              <Sparkles className="h-3.5 w-3.5" />
              <span>Zero-Login Customer Self-Service Portal</span>
            </div>

            <h1 className="mt-4 text-4xl font-bold tracking-tight text-slate-900 sm:text-5xl">
              Fast, transparent repairs for your{" "}
              <span className="text-blue-600">laptops, phones &amp; electronics</span>.
            </h1>

            <p className="mt-4 max-w-2xl text-base leading-relaxed text-slate-600 sm:text-lg">
              Book an In-Shop drop-off or doorstep Home Service in under a minute, track live
              repair milestones with itemized spare parts, and approve estimates online with full
              GST billing transparency.
            </p>

            <div className="mt-7 flex flex-wrap items-center gap-3">
              <Link
                to="/book"
                className="inline-flex items-center gap-2 rounded-xl bg-blue-600 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-blue-700"
              >
                <CalendarPlus className="h-4 w-4" />
                <span>Book a Repair</span>
                <ArrowRight className="h-4 w-4" />
              </Link>

              <button
                type="button"
                onClick={handleTrySample}
                className="inline-flex items-center gap-2 rounded-xl border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-800 shadow-sm transition hover:bg-slate-100 cursor-pointer"
              >
                <Search className="h-4 w-4 text-blue-600" />
                <span>Try Live Demo Order ({DEMO_ORDER_NUMBER})</span>
              </button>
            </div>

            <div className="mt-8 grid grid-cols-3 gap-4 border-t border-slate-200 pt-6 text-sm">
              <div>
                <p className="font-semibold text-slate-900">100% Live CRM</p>
                <p className="text-xs text-slate-500">Synced with Salesforce triggers</p>
              </div>
              <div>
                <p className="font-semibold text-slate-900">Upfront Estimates</p>
                <p className="text-xs text-slate-500">One-click approve or reject</p>
              </div>
              <div>
                <p className="font-semibold text-slate-900">GST Invoices</p>
                <p className="text-xs text-slate-500">Auto-calculated parts &amp; tax</p>
              </div>
            </div>
          </div>

          {/* Quick Track Card */}
          <div className="lg:col-span-5">
            <div className="rounded-2xl border border-slate-200 bg-white p-6 shadow-md">
              <h2 className="text-lg font-semibold text-slate-900">Quick Order Lookup</h2>
              <p className="mt-1 text-sm text-slate-500">
                Enter your FixPro order number and registered email to view live status and
                estimates.
              </p>

              <form onSubmit={handleQuickTrack} className="mt-5 space-y-4">
                <div>
                  <label
                    htmlFor="home-order"
                    className="block text-xs font-semibold uppercase tracking-wide text-slate-600"
                  >
                    Order Number
                  </label>
                  <input
                    id="home-order"
                    type="text"
                    required
                    placeholder={`e.g. ${DEMO_ORDER_NUMBER}`}
                    value={orderNumber}
                    onChange={(e) => setOrderNumber(e.target.value)}
                    className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
                  />
                </div>

                <div>
                  <label
                    htmlFor="home-email"
                    className="block text-xs font-semibold uppercase tracking-wide text-slate-600"
                  >
                    Registered Email
                  </label>
                  <input
                    id="home-email"
                    type="email"
                    required
                    placeholder="you@example.com"
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    className="mt-1.5 w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-600 focus:ring-2 focus:ring-blue-100"
                  />
                </div>

                <button
                  type="submit"
                  className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-slate-900 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-slate-800 cursor-pointer"
                >
                  <Search className="h-4 w-4" />
                  <span>Track Repair Status</span>
                </button>
              </form>

              <div className="mt-4 rounded-xl bg-slate-50 p-3 text-xs text-slate-600">
                <span className="font-semibold text-slate-800">Evaluating this portal?</span>{" "}
                Click{" "}
                <button
                  type="button"
                  onClick={handleTrySample}
                  className="font-semibold text-blue-600 underline hover:text-blue-700 cursor-pointer"
                >
                  Load Sample Order
                </button>{" "}
                to inspect a live repair ticket with itemized spare parts and a pending customer
                estimate.
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Supported Devices */}
      <section className="mx-auto mt-12 max-w-6xl px-4 sm:px-6">
        <h2 className="text-xl font-bold text-slate-900">What we service</h2>
        <div className="mt-5 grid gap-5 md:grid-cols-3">
          {[
            {
              icon: Laptop,
              title: "Laptops & MacBooks",
              desc: "Battery replacements, thermal paste & fan cleaning, SSD/RAM upgrades, and display repairs.",
            },
            {
              icon: Smartphone,
              title: "Smartphones",
              desc: "OEM-grade display replacements, charging port fixes, battery swaps, and speaker diagnostics.",
            },
            {
              icon: Cpu,
              title: "Small Electronics",
              desc: "Tablets, smartwatches, power adapters, and audio gear serviced with genuine spare inventory.",
            },
          ].map((item) => (
            <div
              key={item.title}
              className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm"
            >
              <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-blue-50 text-blue-600">
                <item.icon className="h-5 w-5" />
              </div>
              <h3 className="mt-4 text-base font-semibold text-slate-900">{item.title}</h3>
              <p className="mt-2 text-sm leading-relaxed text-slate-600">{item.desc}</p>
            </div>
          ))}
        </div>
      </section>

      {/* How It Works */}
      <section className="mx-auto mt-12 max-w-6xl px-4 sm:px-6">
        <div className="rounded-2xl border border-slate-200 bg-white p-6 sm:p-8">
          <h2 className="text-xl font-bold text-slate-900">How FixPro works</h2>
          <div className="mt-6 grid gap-6 md:grid-cols-3">
            <div className="flex gap-3.5">
              <Clock className="mt-0.5 h-5 w-5 shrink-0 text-blue-600" />
              <div>
                <h3 className="text-sm font-semibold text-slate-900">1. Book In-Shop or Home Visit</h3>
                <p className="mt-1 text-sm text-slate-600">
                  Submit device details and receive an instant FixPro order number stored directly in Salesforce.
                </p>
              </div>
            </div>

            <div className="flex gap-3.5">
              <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-blue-600" />
              <div>
                <h3 className="text-sm font-semibold text-slate-900">2. Review &amp; Approve Estimate</h3>
                <p className="mt-1 text-sm text-slate-600">
                  Once technicians log spare parts, view itemized pricing in INR and approve or reject online.
                </p>
              </div>
            </div>

            <div className="flex gap-3.5">
              <ShieldCheck className="mt-0.5 h-5 w-5 shrink-0 text-blue-600" />
              <div>
                <h3 className="text-sm font-semibold text-slate-900">3. Track Delivery &amp; Warranty</h3>
                <p className="mt-1 text-sm text-slate-600">
                  Follow progress in real time through completion, GST billing, and automatic warranty tracking.
                </p>
              </div>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}