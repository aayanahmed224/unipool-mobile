// =====================================================================
// UniPool Admin panel
// Plain JavaScript (ES modules) + Firebase Web SDK. Reads the same live
// Firestore database as the mobile app. Firestore rules give extra access
// only to accounts listed in admins/{uid}.
// =====================================================================

import { auth, db } from "./firebase-config.js";
import {
  onAuthStateChanged, signInWithEmailAndPassword, signInWithPopup,
  GoogleAuthProvider, signOut,
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import {
  collection, doc, onSnapshot, getDoc, getDocs, updateDoc, setDoc,
  deleteDoc, query, orderBy, serverTimestamp,
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js";

// ---------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];

/** Escape text before putting it in HTML (user data is never trusted). */
const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => (
  { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

const toDate = (v) => (v && typeof v.toDate === "function" ? v.toDate() : v instanceof Date ? v : null);
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const fmtDate = (d) => (d ? `${d.getDate()} ${MONTHS[d.getMonth()]} ${d.getFullYear()}` : "—");
const fmtTime = (d) => (d ? d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }) : "");
const fmtDT = (d) => (d ? `${fmtDate(d)}, ${fmtTime(d)}` : "—");
const ago = (d) => {
  if (!d) return "";
  const s = (Date.now() - d.getTime()) / 1000;
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)}m ago`;
  if (s < 86400) return `${Math.floor(s / 3600)}h ago`;
  return `${Math.floor(s / 86400)}d ago`;
};
const rs = (n) => `Rs ${Number(n || 0).toLocaleString()}`;
const initials = (name) => String(name || "?").trim().split(/\s+/).slice(0, 2).map((p) => p[0]?.toUpperCase() || "").join("") || "?";
const sameDay = (a, b) => a && b && a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();

function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.add("show");
  clearTimeout(toast._t);
  toast._t = setTimeout(() => t.classList.remove("show"), 2800);
}

/** Ask for text (e.g. a reason). Resolves to the text, or null if cancelled. */
function ask(title, text, { placeholder = "", value = "", okLabel = "OK", required = false } = {}) {
  const dlg = $("#promptDlg");
  $("#promptTitle").textContent = title;
  $("#promptText").textContent = text;
  const input = $("#promptInput");
  input.value = value;
  input.placeholder = placeholder;
  $("#promptOk").textContent = okLabel;
  dlg.showModal();
  input.focus();
  return new Promise((resolve) => {
    dlg.addEventListener("close", function onClose() {
      dlg.removeEventListener("close", onClose);
      if (dlg.returnValue !== "ok") return resolve(null);
      const v = input.value.trim();
      if (required && !v) { toast("Please write a reason."); return resolve(null); }
      resolve(v);
    });
  });
}

const confirmBox = (title, text, okLabel = "Yes") =>
  ask(title, text, { okLabel }).then((v) => v !== null);

function avatarHtml(u, cls = "") {
  if (u?.photo) return `<div class="avatar ${cls}"><img src="data:image/jpeg;base64,${esc(u.photo)}" alt=""></div>`;
  return `<div class="avatar ${cls}">${esc(initials(u?.name))}</div>`;
}

function downloadCsv(name, rows) {
  if (!rows.length) return toast("Nothing to export.");
  const cols = Object.keys(rows[0]);
  const cell = (v) => `"${String(v ?? "").replace(/"/g, '""')}"`;
  const csv = [cols.map(cell).join(","), ...rows.map((r) => cols.map((c) => cell(r[c])).join(","))].join("\r\n");
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob(["﻿" + csv], { type: "text/csv;charset=utf-8" }));
  a.download = `${name}-${new Date().toISOString().slice(0, 10)}.csv`;
  a.click();
  URL.revokeObjectURL(a.href);
}

// ---------------------------------------------------------------------
// Live data (same shapes as the app's Firestore documents)
// ---------------------------------------------------------------------
const data = {
  users: new Map(), rides: new Map(), bookings: new Map(), reports: new Map(),
  verifications: new Map(), reviews: new Map(), config: {},
  loaded: new Set(),
};
const unsubs = [];

function rideWhen(r) {
  return toDate(r.departAt) || (toDate(r.createdAt) ? new Date(toDate(r.createdAt).getTime() + 12 * 3600e3) : new Date());
}
function rideState(r) {
  if (r.status === "cancelled") return "cancelled";
  return Date.now() > rideWhen(r).getTime() + 15 * 60e3 ? "completed" : "upcoming";
}
function vehicleType(r) {
  if (r.vehicleType) return r.vehicleType;
  const n = String(r.vehicle || "").toLowerCase();
  return /bike|motor|cg|cd ?70|125|70cc|yamaha|ybr|gs ?150|gd ?110|road prince|united|unique|super power|scooter|vespa/.test(n) ? "bike" : "car";
}
function bookingState(b) {
  const ride = data.rides.get(b.rideId);
  if (b.status === "cancelled" || ride?.status === "cancelled" || (!ride && data.loaded.has("rides") && !b.departAt)) return "cancelled";
  const when = ride ? rideWhen(ride) : toDate(b.departAt);
  if (when && Date.now() > when.getTime() + 15 * 60e3) return "completed";
  return "upcoming";
}
const refundDue = (b) => bookingState(b) === "cancelled" && b.payStatus === "paid";
const userName = (uid, fallback = "Unknown") => data.users.get(uid)?.name || fallback;

function listen(name, ref, key = name) {
  unsubs.push(onSnapshot(ref, (snap) => {
    const map = data[key];
    map.clear();
    snap.forEach((d) => map.set(d.id, { id: d.id, ...d.data() }));
    data.loaded.add(key);
    scheduleRender();
  }, (err) => {
    console.error(name, err);
    toast(`Could not load ${name}: ${err.code || err.message}`);
  }));
}

function startData() {
  listen("users", collection(db, "users"));
  listen("rides", collection(db, "rides"));
  listen("bookings", collection(db, "bookings"));
  listen("reports", collection(db, "reports"));
  listen("verifications", collection(db, "verifications"));
  listen("reviews", collection(db, "reviews"));
  unsubs.push(onSnapshot(doc(db, "config", "app"), (d) => {
    data.config = d.data() || {};
    data.loaded.add("config");
    scheduleRender();
  }, () => {}));
}
function stopData() {
  unsubs.splice(0).forEach((u) => u());
  Object.values(data).forEach((v) => v instanceof Map && v.clear());
  data.loaded.clear();
}

let renderQueued = false;
function scheduleRender() {
  if (renderQueued) return;
  renderQueued = true;
  requestAnimationFrame(() => { renderQueued = false; render(); refreshDrawer(); });
}

// ---------------------------------------------------------------------
// Pages
// ---------------------------------------------------------------------
const PAGES = [
  { id: "dashboard", ico: "📊", label: "Dashboard", sub: "Live overview of UniPool" },
  { id: "verifications", ico: "🛡️", label: "ID verification", sub: "Check CNIC and licence photos" },
  { id: "users", ico: "👥", label: "Users", sub: "Members, roles and account status" },
  { id: "rides", ico: "🚗", label: "Rides", sub: "Every ride posted by drivers" },
  { id: "bookings", ico: "🎫", label: "Bookings & payments", sub: "Seats, payments and refunds" },
  { id: "reports", ico: "🚩", label: "Reports", sub: "Complaints from users" },
  { id: "reviews", ico: "⭐", label: "Reviews", sub: "Ratings users gave each other" },
  { id: "announcements", ico: "📣", label: "Announcements", sub: "A message on every user's Home screen" },
];
const ui = { page: "dashboard", tab: {}, search: {}, filter: {}, drawer: null };
const charts = {};

function currentPage() {
  const id = location.hash.replace("#", "");
  return PAGES.some((p) => p.id === id) ? id : "dashboard";
}

function renderNav() {
  const pendingVer = [...data.verifications.values()].filter((v) => v.status === "pending").length;
  const openReports = [...data.reports.values()].filter((r) => (r.status || "open") === "open").length;
  const refunds = [...data.bookings.values()].filter(refundDue).length;
  const badge = { verifications: pendingVer, reports: openReports, bookings: refunds };
  $("#sideNav").innerHTML = PAGES.map((p) => `
    <a class="side-link ${p.id === ui.page ? "active" : ""}" href="#${p.id}">
      <span class="ico">${p.ico}</span>${esc(p.label)}
      ${badge[p.id] ? `<span class="badge">${badge[p.id]}</span>` : ""}
    </a>`).join("");
}

function render() {
  if ($("#appView").hidden) return;
  ui.page = currentPage();
  const page = PAGES.find((p) => p.id === ui.page);
  $("#pageTitle").textContent = page.label;
  $("#pageSub").textContent = page.sub;
  $("#topActions").innerHTML = "";
  renderNav();
  const view = $("#view");
  const keep = document.activeElement?.id;
  const caret = document.activeElement?.selectionStart;
  ({
    dashboard: renderDashboard, verifications: renderVerifications, users: renderUsers,
    rides: renderRides, bookings: renderBookings, reports: renderReports,
    reviews: renderReviews, announcements: renderAnnouncements,
  })[ui.page](view);
  // Keep typing focus in search boxes across live re-renders
  if (keep && $(`#${keep}`)) {
    const el = $(`#${keep}`);
    el.focus();
    if (caret != null && el.setSelectionRange) el.setSelectionRange(caret, caret);
  }
}

function tabsHtml(page, tabs) {
  const cur = ui.tab[page] || tabs[0][0];
  return `<div class="tabs">${tabs.map(([id, label, n]) =>
    `<button type="button" data-tab="${id}" class="${id === cur ? "on" : ""}">${esc(label)}${n != null ? ` (${n})` : ""}</button>`).join("")}</div>`;
}
function bindTabs(view, page) {
  $$("[data-tab]", view).forEach((b) => b.addEventListener("click", () => { ui.tab[page] = b.dataset.tab; render(); }));
}
function bindSearch(view, page) {
  const s = $(`#q-${page}`, view);
  if (s) s.addEventListener("input", () => { ui.search[page] = s.value; render(); });
}
const matches = (page, ...fields) => {
  const q = (ui.search[page] || "").trim().toLowerCase();
  return !q || fields.some((f) => String(f ?? "").toLowerCase().includes(q));
};
const loading = (key) => (data.loaded.has(key) ? "" : `<div class="empty">Loading…</div>`);

// ----- Dashboard ------------------------------------------------------
function renderDashboard(view) {
  const users = [...data.users.values()].filter((u) => !u.deleted);
  const rides = [...data.rides.values()];
  const bookings = [...data.bookings.values()];
  const now = new Date();
  const drivers = users.filter((u) => u.isDriver).length;
  const upcoming = rides.filter((r) => rideState(r) === "upcoming").length;
  const today = rides.filter((r) => sameDay(rideWhen(r), now) && r.status !== "cancelled").length;
  const liveBookings = bookings.filter((b) => b.status !== "cancelled");
  const paid = bookings.filter((b) => b.payStatus === "paid" && bookingState(b) !== "cancelled");
  const revenue = paid.reduce((s, b) => s + (b.pricePerSeat || 0), 0);
  const pendingVer = [...data.verifications.values()].filter((v) => v.status === "pending").length;
  const openReports = [...data.reports.values()].filter((r) => (r.status || "open") === "open").length;
  const refunds = bookings.filter(refundDue).length;
  const suspended = users.filter((u) => u.status === "suspended").length;
  const reviews = [...data.reviews.values()];
  const avgStars = reviews.length ? (reviews.reduce((s, r) => s + (r.stars || 0), 0) / reviews.length).toFixed(1) : "—";

  const kpi = (label, value, hint = "", go = "", alert = false) =>
    `<div class="kpi ${go ? "click" : ""} ${alert ? "alert" : ""}" ${go ? `data-go="${go}"` : ""}>
      <div class="label">${esc(label)}</div><div class="value">${esc(value)}</div><div class="hint">${esc(hint)}</div></div>`;

  // Rides per day, last 14 days
  const days = [...Array(14)].map((_, i) => { const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() - 13 + i); return d; });
  const perDay = days.map((d) => rides.filter((r) => sameDay(toDate(r.createdAt), d)).length);
  const bookPerDay = days.map((d) => bookings.filter((b) => sameDay(toDate(b.createdAt), d)).length);

  const recent = rides.slice().sort((a, b) => (toDate(b.createdAt) || 0) - (toDate(a.createdAt) || 0)).slice(0, 6);

  view.innerHTML = `
    ${loading("users")}
    <div class="kpis">
      ${kpi("Members", users.length, `${drivers} in driver mode · ${users.length - drivers} riders`, "users")}
      ${kpi("Upcoming rides", upcoming, `${today} today`, "rides")}
      ${kpi("Rides posted", rides.length, `${rides.filter((r) => r.status === "cancelled").length} cancelled`, "rides")}
      ${kpi("Seats booked", liveBookings.length, `${bookings.length - liveBookings.length} cancelled by riders`, "bookings")}
      ${kpi("Payments confirmed", rs(revenue), `${paid.length} paid seats`, "bookings")}
      ${kpi("Average rating", avgStars === "—" ? "—" : `★ ${avgStars}`, `${reviews.length} reviews`, "reviews")}
      ${kpi("Pending ID checks", pendingVer, "Waiting for review", "verifications", pendingVer > 0)}
      ${kpi("Open reports", openReports, "Need attention", "reports", openReports > 0)}
      ${kpi("Refunds due", refunds, "Paid but cancelled", "bookings", refunds > 0)}
      ${kpi("Suspended", suspended, "Accounts paused", "users")}
    </div>
    <div class="grid-2">
      <div class="panel"><h3>Activity, last 14 days</h3><div class="chart-box"><canvas id="chActivity"></canvas></div></div>
      <div class="panel"><h3>Bike vs car</h3><div class="chart-box"><canvas id="chVehicle"></canvas></div></div>
    </div>
    <div class="grid-2" style="margin-top:16px">
      <div class="panel"><h3>Latest rides <a class="btn ghost sm" href="#rides">All rides</a></h3>
        <div class="mini-list">${recent.map((r) => `
          <div class="mini-item" data-ride="${esc(r.id)}" style="cursor:pointer">
            <div><b>${esc(r.from)} → ${esc(r.to)}</b><small>${esc(r.driverName)} · ${vehicleType(r) === "bike" ? "🏍" : "🚗"} ${esc(r.vehicle)}</small></div>
            <div style="text-align:right">${statePill(rideState(r))}<small>${esc(fmtDT(rideWhen(r)))}</small></div>
          </div>`).join("") || `<div class="empty">No rides yet.</div>`}</div>
      </div>
      <div class="panel"><h3>Payments</h3><div class="chart-box"><canvas id="chPay"></canvas></div></div>
    </div>`;

  $$("[data-go]", view).forEach((el) => el.addEventListener("click", () => (location.hash = el.dataset.go)));
  $$("[data-ride]", view).forEach((el) => el.addEventListener("click", () => openRide(el.dataset.ride)));

  if (!window.Chart) return;
  const css = getComputedStyle(document.documentElement);
  const ink = css.getPropertyValue("--slate").trim();
  const grid = css.getPropertyValue("--line").trim();
  Chart.defaults.color = ink;
  Chart.defaults.font.family = "Barlow, system-ui, sans-serif";
  Object.values(charts).forEach((c) => c.destroy());

  charts.activity = new Chart($("#chActivity"), {
    type: "bar",
    data: {
      labels: days.map((d) => `${d.getDate()} ${MONTHS[d.getMonth()]}`),
      datasets: [
        { label: "Rides posted", data: perDay, backgroundColor: "#2f8f5b", borderRadius: 6 },
        { label: "Seats booked", data: bookPerDay, backgroundColor: "#f2a531", borderRadius: 6 },
      ],
    },
    options: { maintainAspectRatio: false, animation: { duration: 400 }, scales: { y: { beginAtZero: true, ticks: { precision: 0 }, grid: { color: grid } }, x: { grid: { display: false } } } },
  });
  const bikes = rides.filter((r) => vehicleType(r) === "bike").length;
  charts.vehicle = new Chart($("#chVehicle"), {
    type: "doughnut",
    data: { labels: ["Bike", "Car"], datasets: [{ data: [bikes, rides.length - bikes], backgroundColor: ["#2f8f5b", "#f2a531"], borderWidth: 0 }] },
    options: { maintainAspectRatio: false, animation: { duration: 400 }, cutout: "62%", plugins: { legend: { position: "bottom" } } },
  });
  const payCount = (s) => bookings.filter((b) => (b.payStatus || "unpaid") === s).length;
  charts.pay = new Chart($("#chPay"), {
    type: "doughnut",
    data: { labels: ["Not paid", "Rider says paid", "Paid", "Refunded"], datasets: [{ data: [payCount("unpaid"), payCount("sent"), payCount("paid"), payCount("refunded")], backgroundColor: ["#9aa8a2", "#f2a531", "#2f8f5b", "#4a7bd1"], borderWidth: 0 }] },
    options: { maintainAspectRatio: false, animation: { duration: 400 }, cutout: "62%", plugins: { legend: { position: "bottom" } } },
  });
}

function statePill(s) {
  return {
    upcoming: `<span class="pill">Upcoming</span>`,
    completed: `<span class="pill grey">Completed</span>`,
    cancelled: `<span class="pill red">Cancelled</span>`,
  }[s] || "";
}
function payPill(b) {
  if (refundDue(b)) return `<span class="pill red">Refund due</span>`;
  return {
    paid: `<span class="pill">Paid</span>`,
    sent: `<span class="pill amber">Rider says paid</span>`,
    refunded: `<span class="pill">Refunded</span>`,
  }[b.payStatus] || `<span class="pill grey">Not paid</span>`;
}

// ----- ID verification ------------------------------------------------
function renderVerifications(view) {
  const all = [...data.verifications.values()];
  const count = (s) => all.filter((v) => v.status === s).length;
  const tab = ui.tab.verifications || "pending";
  const list = all.filter((v) => v.status === tab)
    .sort((a, b) => (toDate(b.submittedAt) || 0) - (toDate(a.submittedAt) || 0));

  const img = (label, b64) => b64
    ? `<figure><img src="data:image/jpeg;base64,${esc(b64)}" alt="${esc(label)}" data-zoom><figcaption>${esc(label)}</figcaption></figure>` : "";

  view.innerHTML = `
    <div class="toolbar">${tabsHtml("verifications", [["pending", "Pending", count("pending")], ["approved", "Approved", count("approved")], ["rejected", "Rejected", count("rejected")]])}</div>
    ${loading("verifications")}
    <div class="cards">${list.map((v) => {
      const u = data.users.get(v.uid) || {};
      return `<div class="vcard">
        <div class="head">${avatarHtml({ ...u, name: v.name })}<div>
          <b>${esc(v.name)}</b> ${v.isDriver ? `<span class="pill amber">Driver</span>` : `<span class="pill grey">Rider</span>`}
          <small style="color:var(--slate);display:block">${esc(v.email)}</small></div></div>
        <dl class="kv" style="margin:0">
          <dt>CNIC</dt><dd>${esc(formatCnic(v.cnicNumber))}</dd>
          ${v.vehicle ? `<dt>Vehicle</dt><dd>${esc(v.vehicle)}</dd>` : ""}
          <dt>Sent</dt><dd>${esc(fmtDT(toDate(v.submittedAt)))}</dd>
          ${v.note ? `<dt>Note</dt><dd>${esc(v.note)}</dd>` : ""}
        </dl>
        <div class="doc-grid">${img("CNIC front", v.cnicFront)}${img("CNIC back", v.cnicBack)}${img("Licence", v.licence)}${img("Student card", v.studentCard)}</div>
        <div class="actions">
          ${v.status !== "approved" ? `<button class="btn sm" data-approve="${esc(v.uid)}">✓ Approve</button>` : ""}
          ${v.status !== "rejected" ? `<button class="btn danger ghost sm" data-reject="${esc(v.uid)}">✕ Reject</button>` : ""}
          <button class="btn ghost sm" data-user="${esc(v.uid)}">Open profile</button>
        </div>
      </div>`;
    }).join("") || `<div class="empty panel">No ${tab} requests.</div>`}</div>`;

  bindTabs(view, "verifications");
  $$("[data-zoom]", view).forEach((im) => im.addEventListener("click", () => zoom(im.src)));
  $$("[data-approve]", view).forEach((b) => b.addEventListener("click", () => approveId(b.dataset.approve)));
  $$("[data-reject]", view).forEach((b) => b.addEventListener("click", () => rejectId(b.dataset.reject)));
  $$("[data-user]", view).forEach((b) => b.addEventListener("click", () => openUser(b.dataset.user)));
}
const formatCnic = (n) => (/^\d{13}$/.test(n || "") ? `${n.slice(0, 5)}-${n.slice(5, 12)}-${n.slice(12)}` : n || "—");

async function approveId(uid) {
  try {
    await updateDoc(doc(db, "verifications", uid), { status: "approved", note: "", reviewedAt: serverTimestamp() });
    await updateDoc(doc(db, "users", uid), { idVerified: true });
    toast("Approved. The user now has the ID verified badge.");
  } catch (e) { toast(`Failed: ${e.code || e.message}`); }
}
async function rejectId(uid) {
  const note = await ask("Reject ID verification", "Tell the user what to fix. They see this note in the app.", { placeholder: "e.g. CNIC photo is blurry", okLabel: "Reject", required: true });
  if (note === null) return;
  try {
    await updateDoc(doc(db, "verifications", uid), { status: "rejected", note, reviewedAt: serverTimestamp() });
    await updateDoc(doc(db, "users", uid), { idVerified: false });
    toast("Rejected. The user can send new photos.");
  } catch (e) { toast(`Failed: ${e.code || e.message}`); }
}

// ----- Users ----------------------------------------------------------
function renderUsers(view) {
  const all = [...data.users.values()].filter((u) => !u.deleted);
  const tab = ui.tab.users || "all";
  const count = (f) => all.filter(f).length;
  const filters = {
    all: () => true,
    drivers: (u) => u.isDriver,
    riders: (u) => !u.isDriver,
    verified: (u) => u.idVerified || u.isVerified,
    suspended: (u) => u.status === "suspended",
  };
  const list = all.filter(filters[tab])
    .filter((u) => matches("users", u.name, u.email, u.university, u.vehicle, u.bike, u.car))
    .sort((a, b) => String(a.name).localeCompare(String(b.name)));

  const ratings = ratingMap();
  $("#topActions").innerHTML = `<button class="btn ghost sm" id="expUsers">⬇ Export CSV</button>`;
  $("#expUsers").onclick = () => downloadCsv("unipool-users", list.map((u) => ({
    name: u.name, email: u.email, mode: u.isDriver ? "driver" : "rider", bike: u.bike || "", car: u.car || "",
    gender: u.gender || "", university: u.university || "", universityEmailVerified: !!u.isVerified,
    idVerified: !!u.idVerified, status: u.status || "active", rating: ratings.get(u.id)?.avg ?? "", reviews: ratings.get(u.id)?.n ?? 0,
  })));

  view.innerHTML = `
    <div class="toolbar">
      <input class="input" id="q-users" placeholder="Search name, email, university, vehicle…" value="${esc(ui.search.users || "")}">
      ${tabsHtml("users", [["all", "All", all.length], ["drivers", "Drivers", count(filters.drivers)], ["riders", "Riders", count(filters.riders)], ["verified", "Verified", count(filters.verified)], ["suspended", "Suspended", count(filters.suspended)]])}
    </div>
    ${loading("users")}
    <div class="table-wrap"><table>
      <thead><tr><th>Member</th><th>Mode</th><th>Vehicles</th><th>Rating</th><th>Badges</th><th>Status</th></tr></thead>
      <tbody>${list.map((u) => {
        const r = ratings.get(u.id);
        return `<tr data-user="${esc(u.id)}">
          <td><div class="who">${avatarHtml(u)}<div><b>${esc(u.name)}</b><small>${esc(u.email)}</small></div></div></td>
          <td>${u.isDriver ? `<span class="pill amber">Driver</span>` : `<span class="pill grey">Rider</span>`}</td>
          <td>${esc([u.bike && `🏍 ${u.bike}`, u.car && `🚗 ${u.car}`].filter(Boolean).join(" · ") || (u.vehicle ? u.vehicle : "—"))}</td>
          <td>${r ? `<span class="stars">★</span> ${r.avg} <small>(${r.n})</small>` : "—"}</td>
          <td>${u.idVerified ? `<span class="pill">🛡 ID</span> ` : ""}${u.isVerified ? `<span class="pill">🎓 Uni</span>` : ""}${!u.idVerified && !u.isVerified ? "—" : ""}</td>
          <td>${u.status === "suspended" ? `<span class="pill red">Suspended</span>` : `<span class="pill">Active</span>`}</td>
        </tr>`;
      }).join("") || `<tr><td colspan="6" class="empty">No members match.</td></tr>`}</tbody>
    </table></div>`;
  bindTabs(view, "users");
  bindSearch(view, "users");
  $$("tr[data-user]", view).forEach((tr) => tr.addEventListener("click", () => openUser(tr.dataset.user)));
}

function ratingMap() {
  const m = new Map();
  for (const r of data.reviews.values()) {
    const e = m.get(r.to) || { sum: 0, n: 0 };
    e.sum += r.stars || 0; e.n += 1;
    m.set(r.to, e);
  }
  for (const e of m.values()) e.avg = (e.sum / e.n).toFixed(1);
  return m;
}

// ----- Rides ----------------------------------------------------------
function renderRides(view) {
  const all = [...data.rides.values()];
  const tab = ui.tab.rides || "upcoming";
  const vt = ui.filter.ridesVehicle || "any";
  const count = (s) => all.filter((r) => rideState(r) === s).length;
  const list = all
    .filter((r) => tab === "all" || rideState(r) === tab)
    .filter((r) => vt === "any" || vehicleType(r) === vt)
    .filter((r) => matches("rides", r.from, r.to, r.driverName, r.vehicle))
    .sort((a, b) => (tab === "upcoming" ? rideWhen(a) - rideWhen(b) : rideWhen(b) - rideWhen(a)));
  const seatsBooked = (r) => [...data.bookings.values()].filter((b) => b.rideId === r.id && b.status !== "cancelled").length;

  $("#topActions").innerHTML = `<button class="btn ghost sm" id="expRides">⬇ Export CSV</button>`;
  $("#expRides").onclick = () => downloadCsv("unipool-rides", list.map((r) => ({
    from: r.from, to: r.to, departs: fmtDT(rideWhen(r)), driver: r.driverName, vehicleType: vehicleType(r),
    vehicle: r.vehicle, fare: r.pricePerSeat, seatsTotal: r.seatsTotal ?? r.seatsLeft, seatsLeft: r.seatsLeft,
    booked: seatsBooked(r), preferences: (r.prefs || []).join(" "), status: rideState(r), cancelReason: r.cancelReason || "",
  })));

  view.innerHTML = `
    <div class="toolbar">
      <input class="input" id="q-rides" placeholder="Search place, driver, vehicle…" value="${esc(ui.search.rides || "")}">
      <select class="input" id="vtSel">
        <option value="any" ${vt === "any" ? "selected" : ""}>Bike & car</option>
        <option value="bike" ${vt === "bike" ? "selected" : ""}>🏍 Bike</option>
        <option value="car" ${vt === "car" ? "selected" : ""}>🚗 Car</option>
      </select>
      ${tabsHtml("rides", [["upcoming", "Upcoming", count("upcoming")], ["completed", "Completed", count("completed")], ["cancelled", "Cancelled", count("cancelled")], ["all", "All", all.length]])}
    </div>
    ${loading("rides")}
    <div class="table-wrap"><table>
      <thead><tr><th>Route</th><th>Departs</th><th>Driver</th><th>Vehicle</th><th>Seats</th><th>Fare</th><th>Status</th></tr></thead>
      <tbody>${list.map((r) => `<tr data-ride="${esc(r.id)}">
        <td><b>${esc(r.from)}</b><small>→ ${esc(r.to)}</small></td>
        <td>${esc(fmtDate(rideWhen(r)))}<small>${esc(r.time || fmtTime(rideWhen(r)))}</small></td>
        <td>${esc(r.driverName)}</td>
        <td>${vehicleType(r) === "bike" ? "🏍" : "🚗"} ${esc(r.vehicle)}</td>
        <td>${seatsBooked(r)} booked<small>${esc(r.seatsLeft)} left</small></td>
        <td>${esc(rs(r.pricePerSeat))}</td>
        <td>${statePill(rideState(r))}</td></tr>`).join("") || `<tr><td colspan="7" class="empty">No rides here.</td></tr>`}</tbody>
    </table></div>`;
  bindTabs(view, "rides");
  bindSearch(view, "rides");
  $("#vtSel", view).addEventListener("change", (e) => { ui.filter.ridesVehicle = e.target.value; render(); });
  $$("tr[data-ride]", view).forEach((tr) => tr.addEventListener("click", () => openRide(tr.dataset.ride)));
}

// ----- Bookings -------------------------------------------------------
function renderBookings(view) {
  const all = [...data.bookings.values()];
  const tab = ui.tab.bookings || "all";
  const filters = {
    all: () => true,
    upcoming: (b) => bookingState(b) === "upcoming",
    toConfirm: (b) => b.payStatus === "sent" && bookingState(b) !== "cancelled",
    refunds: refundDue,
    paid: (b) => b.payStatus === "paid" || b.payStatus === "refunded",
    cancelled: (b) => bookingState(b) === "cancelled",
  };
  const count = (k) => all.filter(filters[k]).length;
  const list = all.filter(filters[tab])
    .filter((b) => matches("bookings", b.route, b.passengerName, b.driverName || userName(b.driverId)))
    .sort((a, b) => (toDate(b.createdAt) || 0) - (toDate(a.createdAt) || 0));

  $("#topActions").innerHTML = `<button class="btn ghost sm" id="expBk">⬇ Export CSV</button>`;
  $("#expBk").onclick = () => downloadCsv("unipool-bookings", list.map((b) => ({
    route: b.route, rider: b.passengerName, driver: b.driverName || userName(b.driverId), booked: fmtDT(toDate(b.createdAt)),
    fare: b.pricePerSeat ?? "", payMethod: b.payMethod || "cash", payStatus: refundDue(b) ? "refund due" : b.payStatus || "unpaid",
    state: bookingState(b), cancelledBy: b.cancelledBy || "", reason: b.cancelReason || "",
  })));

  view.innerHTML = `
    <div class="toolbar">
      <input class="input" id="q-bookings" placeholder="Search route, rider, driver…" value="${esc(ui.search.bookings || "")}">
      ${tabsHtml("bookings", [["all", "All", all.length], ["upcoming", "Upcoming", count("upcoming")], ["toConfirm", "Awaiting driver", count("toConfirm")], ["refunds", "Refunds due", count("refunds")], ["paid", "Paid / refunded", count("paid")], ["cancelled", "Cancelled", count("cancelled")]])}
    </div>
    ${loading("bookings")}
    <div class="table-wrap"><table>
      <thead><tr><th>Route</th><th>Rider</th><th>Driver</th><th>Booked</th><th>Fare</th><th>Payment</th><th>Trip</th></tr></thead>
      <tbody>${list.map((b) => `<tr data-booking="${esc(b.id)}">
        <td><b>${esc(b.route || "Ride")}</b><small>${esc(b.time || "")}</small></td>
        <td>${esc(b.passengerName)}</td>
        <td>${esc(b.driverName || userName(b.driverId))}</td>
        <td>${esc(ago(toDate(b.createdAt)))}</td>
        <td>${b.pricePerSeat ? esc(rs(b.pricePerSeat)) : "—"}<small>${esc(payLabel(b.payMethod))}</small></td>
        <td>${payPill(b)}</td>
        <td>${statePill(bookingState(b))}</td></tr>`).join("") || `<tr><td colspan="7" class="empty">No bookings here.</td></tr>`}</tbody>
    </table></div>`;
  bindTabs(view, "bookings");
  bindSearch(view, "bookings");
  $$("tr[data-booking]", view).forEach((tr) => tr.addEventListener("click", () => openBooking(tr.dataset.booking)));
}
const payLabel = (m) => ({ cash: "Cash", jazzcash: "JazzCash", easypaisa: "Easypaisa", bank: "Bank transfer" })[m] || "Cash";

// ----- Reports --------------------------------------------------------
function renderReports(view) {
  const all = [...data.reports.values()];
  const tab = ui.tab.reports || "open";
  const count = (s) => all.filter((r) => (r.status || "open") === s).length;
  const list = all.filter((r) => (r.status || "open") === tab)
    .sort((a, b) => (toDate(b.createdAt) || 0) - (toDate(a.createdAt) || 0));
  const against = new Map();
  all.forEach((r) => against.set(r.against, (against.get(r.against) || 0) + 1));

  view.innerHTML = `
    <div class="toolbar">${tabsHtml("reports", [["open", "Open", count("open")], ["reviewing", "Reviewing", count("reviewing")], ["closed", "Closed", count("closed")]])}</div>
    ${loading("reports")}
    <div class="cards">${list.map((r) => {
      const target = data.users.get(r.against);
      return `<div class="vcard" data-report="${esc(r.id)}" style="cursor:pointer">
        <div class="head">${avatarHtml(target || { name: r.againstName })}<div>
          <b>${esc(r.againstName)}</b> ${target?.status === "suspended" ? `<span class="pill red">Suspended</span>` : ""}
          <small style="color:var(--slate);display:block">${against.get(r.against)} report(s) in total</small></div></div>
        <div><span class="pill red">🚩 ${esc(r.reason)}</span></div>
        ${r.details ? `<p style="margin:0">${esc(r.details)}</p>` : ""}
        <small style="color:var(--slate)">From ${esc(r.fromName)} · ${esc(ago(toDate(r.createdAt)))}</small>
      </div>`;
    }).join("") || `<div class="empty panel">No ${tab} reports. 🎉</div>`}</div>`;
  bindTabs(view, "reports");
  $$("[data-report]", view).forEach((c) => c.addEventListener("click", () => openReport(c.dataset.report)));
}

// ----- Reviews --------------------------------------------------------
function renderReviews(view) {
  const all = [...data.reviews.values()];
  const tab = ui.tab.reviews || "all";
  const list = all
    .filter((r) => tab === "all" || (tab === "low" ? r.stars <= 2 : r.stars >= 4))
    .filter((r) => matches("reviews", r.fromName, userName(r.to), r.comment))
    .sort((a, b) => (toDate(b.createdAt) || 0) - (toDate(a.createdAt) || 0));
  const stars = (n) => "★".repeat(n) + "☆".repeat(5 - n);
  view.innerHTML = `
    <div class="toolbar">
      <input class="input" id="q-reviews" placeholder="Search name or comment…" value="${esc(ui.search.reviews || "")}">
      ${tabsHtml("reviews", [["all", "All", all.length], ["low", "1–2 stars", all.filter((r) => r.stars <= 2).length], ["high", "4–5 stars", all.filter((r) => r.stars >= 4).length]])}
    </div>
    ${loading("reviews")}
    <div class="table-wrap"><table>
      <thead><tr><th>Stars</th><th>From</th><th>About</th><th>Comment</th><th>When</th><th></th></tr></thead>
      <tbody>${list.map((r) => `<tr>
        <td><span class="stars">${stars(r.stars || 0)}</span></td>
        <td>${esc(r.fromName)}</td>
        <td><a href="#" data-user="${esc(r.to)}">${esc(userName(r.to))}</a></td>
        <td>${esc(r.comment || "—")}</td>
        <td>${esc(ago(toDate(r.createdAt)))}</td>
        <td><button class="btn danger ghost sm" data-del="${esc(r.id)}">Remove</button></td></tr>`).join("") || `<tr><td colspan="6" class="empty">No reviews yet.</td></tr>`}</tbody>
    </table></div>`;
  bindTabs(view, "reviews");
  bindSearch(view, "reviews");
  $$("[data-user]", view).forEach((a) => a.addEventListener("click", (e) => { e.preventDefault(); openUser(a.dataset.user); }));
  $$("[data-del]", view).forEach((b) => b.addEventListener("click", async (e) => {
    e.stopPropagation();
    if (!(await confirmBox("Remove review?", "It disappears from the user's rating. This cannot be undone.", "Remove"))) return;
    try { await deleteDoc(doc(db, "reviews", b.dataset.del)); toast("Review removed."); }
    catch (err) { toast(`Failed: ${err.code || err.message}`); }
  }));
}

// ----- Announcements --------------------------------------------------
function renderAnnouncements(view) {
  const cur = data.config || {};
  const draftText = ui.filter.annText ?? cur.announcement ?? "";
  const draftLevel = ui.filter.annLevel ?? cur.announcementLevel ?? "info";
  view.innerHTML = `
    <div class="grid-2">
      <div class="panel">
        <h3>Message for all users</h3>
        <div class="field"><label for="annText">Text (shown at the top of Home in the app)</label>
          <textarea class="input" id="annText" maxlength="240" placeholder="e.g. Campus closed on Friday. No rides needed.">${esc(draftText)}</textarea></div>
        <div class="field"><label for="annLevel">Style</label>
          <select class="input" id="annLevel">
            <option value="info" ${draftLevel === "info" ? "selected" : ""}>📣 Info (green)</option>
            <option value="warning" ${draftLevel === "warning" ? "selected" : ""}>⚠️ Warning (amber)</option>
          </select></div>
        <div class="actions">
          <button class="btn" id="annSave">Publish</button>
          <button class="btn danger ghost" id="annClear" ${cur.announcement ? "" : "disabled"}>Remove announcement</button>
        </div>
      </div>
      <div class="panel">
        <h3>Preview</h3>
        <div id="annPreview"></div>
        <p style="color:var(--slate);margin-top:16px">Currently live: ${cur.announcement ? `<b>${esc(cur.announcement)}</b>` : "nothing"}</p>
      </div>
    </div>`;
  const preview = () => {
    const t = $("#annText").value.trim();
    const lvl = $("#annLevel").value;
    $("#annPreview").innerHTML = t
      ? `<div class="announce-preview ${lvl}">${lvl === "warning" ? "⚠️" : "📣"}<span>${esc(t)}</span></div>`
      : `<div class="empty">Write a message to preview it.</div>`;
  };
  preview();
  $("#annText").addEventListener("input", (e) => { ui.filter.annText = e.target.value; preview(); });
  $("#annLevel").addEventListener("change", (e) => { ui.filter.annLevel = e.target.value; preview(); });
  $("#annSave").addEventListener("click", async () => {
    const text = $("#annText").value.trim();
    if (!text) return toast("Write a message first.");
    try {
      await setDoc(doc(db, "config", "app"), { announcement: text, announcementLevel: $("#annLevel").value, announcementAt: serverTimestamp() }, { merge: true });
      delete ui.filter.annText; delete ui.filter.annLevel;
      toast("Published. Users see it on Home now.");
    } catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
  $("#annClear").addEventListener("click", async () => {
    if (!(await confirmBox("Remove announcement?", "The banner disappears from everyone's Home.", "Remove"))) return;
    try {
      await setDoc(doc(db, "config", "app"), { announcement: "" }, { merge: true });
      delete ui.filter.annText;
      toast("Announcement removed.");
    } catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
}

// ---------------------------------------------------------------------
// Drawer (details)
// ---------------------------------------------------------------------
function openDrawer(kind, id) {
  ui.drawer = { kind, id };
  $("#drawer").classList.add("open");
  $("#drawerBg").classList.add("open");
  refreshDrawer(true);
}
function closeDrawer() {
  ui.drawer = null;
  $("#drawer").classList.remove("open");
  $("#drawerBg").classList.remove("open");
}
let drawerToken = 0;
function refreshDrawer(first = false) {
  if (!ui.drawer) return;
  const { kind, id } = ui.drawer;
  const scroll = $("#drawer").scrollTop;
  ({ user: drawUser, ride: drawRide, booking: drawBooking, report: drawReport })[kind](id, ++drawerToken);
  if (!first) $("#drawer").scrollTop = scroll;
}
const openUser = (id) => openDrawer("user", id);
const openRide = (id) => openDrawer("ride", id);
const openBooking = (id) => openDrawer("booking", id);
const openReport = (id) => openDrawer("report", id);

const closeBtn = `<button class="btn ghost sm close" data-close type="button">✕</button>`;
function bindDrawer() {
  const d = $("#drawer");
  $$("[data-close]", d).forEach((b) => (b.onclick = closeDrawer));
  $$("[data-user]", d).forEach((b) => (b.onclick = (e) => { e.preventDefault(); openUser(b.dataset.user); }));
  $$("[data-ride]", d).forEach((b) => (b.onclick = (e) => { e.preventDefault(); openRide(b.dataset.ride); }));
  $$("[data-booking]", d).forEach((b) => (b.onclick = (e) => { e.preventDefault(); openBooking(b.dataset.booking); }));
  $$("[data-zoom]", d).forEach((im) => (im.onclick = () => zoom(im.src)));
}

// Private data (phone, wallet) loaded once per open
const privateCache = new Map();
async function loadPrivate(uid) {
  if (privateCache.has(uid)) return privateCache.get(uid);
  const p = Promise.all([
    getDoc(doc(db, "users", uid, "private", "contact")).catch(() => null),
    getDoc(doc(db, "users", uid, "private", "payout")).catch(() => null),
  ]).then(([c, p]) => ({ phone: c?.data()?.phone || "", payout: p?.data() || {} }));
  privateCache.set(uid, p);
  return p;
}
const prettyPhone = (p) => (/^\+923\d{9}$/.test(p || "") ? `0${p.slice(3, 6)} ${p.slice(6)}` : p || "Not added");

function drawUser(uid, token) {
  const u = data.users.get(uid);
  const d = $("#drawer");
  if (!u) { d.innerHTML = `${closeBtn}<h2>Member</h2><div class="empty">Not found.</div>`; return bindDrawer(); }
  const r = ratingMap().get(uid);
  const rides = [...data.rides.values()].filter((x) => x.driverId === uid).sort((a, b) => rideWhen(b) - rideWhen(a));
  const bookings = [...data.bookings.values()].filter((b) => b.passengerId === uid).sort((a, b) => (toDate(b.createdAt) || 0) - (toDate(a.createdAt) || 0));
  const reviews = [...data.reviews.values()].filter((x) => x.to === uid);
  const reports = [...data.reports.values()].filter((x) => x.against === uid);
  const ver = data.verifications.get(uid);
  const suspended = u.status === "suspended";

  d.innerHTML = `${closeBtn}
    <div style="display:flex;gap:14px;align-items:center;margin-bottom:12px">${avatarHtml(u, "lg")}
      <div><h2 style="margin:0">${esc(u.name)}</h2><div style="color:var(--slate)">${esc(u.email)}</div>
      <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap">
        ${u.isDriver ? `<span class="pill amber">Driver mode</span>` : `<span class="pill grey">Rider mode</span>`}
        ${suspended ? `<span class="pill red">Suspended</span>` : `<span class="pill">Active</span>`}
        ${u.idVerified ? `<span class="pill">🛡 ID verified</span>` : ""}${u.isVerified ? `<span class="pill">🎓 University</span>` : ""}
      </div></div></div>
    <section><h3>Actions</h3><div class="actions">
      ${suspended ? `<button class="btn sm" id="unsus">Unsuspend</button>` : `<button class="btn danger sm" id="sus">Suspend account</button>`}
      ${u.idVerified ? `<button class="btn ghost sm" id="unver">Remove ID badge</button>` : `<button class="btn ghost sm" id="ver">Give ID badge</button>`}
    </div>${suspended && u.statusNote ? `<p style="margin:10px 0 0;color:var(--danger)">Reason: ${esc(u.statusNote)}</p>` : ""}</section>
    <section><h3>Details</h3><dl class="kv">
      <dt>Mobile</dt><dd id="pvPhone">Loading…</dd>
      <dt>Gender</dt><dd>${esc(u.gender ? u.gender[0].toUpperCase() + u.gender.slice(1) : "Not set")}</dd>
      <dt>University</dt><dd>${esc(u.university || "Not set")}</dd>
      <dt>Bike</dt><dd>${esc(u.bike || (vehicleType({ vehicle: u.vehicle }) === "bike" ? u.vehicle : "") || "—")}</dd>
      <dt>Car</dt><dd>${esc(u.car || (u.vehicle && vehicleType({ vehicle: u.vehicle }) === "car" ? u.vehicle : "") || "—")}</dd>
      <dt>Gets paid by</dt><dd id="pvPay">Loading…</dd>
      <dt>Rating</dt><dd>${r ? `★ ${r.avg} from ${r.n} review(s)` : "No reviews yet"}</dd>
      <dt>ID check</dt><dd>${ver ? esc(ver.status) : "Not requested"}</dd>
    </dl></section>
    <section><h3>Rides offered (${rides.length})</h3><div class="mini-list">${rides.slice(0, 8).map((x) => `
      <a class="mini-item" href="#" data-ride="${esc(x.id)}" style="text-decoration:none;color:inherit">
        <div><b>${esc(x.from)} → ${esc(x.to)}</b><small>${esc(fmtDT(rideWhen(x)))}</small></div>${statePill(rideState(x))}</a>`).join("") || `<small>None</small>`}</div></section>
    <section><h3>Seats booked (${bookings.length})</h3><div class="mini-list">${bookings.slice(0, 8).map((b) => `
      <a class="mini-item" href="#" data-booking="${esc(b.id)}" style="text-decoration:none;color:inherit">
        <div><b>${esc(b.route)}</b><small>with ${esc(b.driverName || userName(b.driverId))}</small></div>${payPill(b)}</a>`).join("") || `<small>None</small>`}</div></section>
    <section><h3>Reviews received (${reviews.length})</h3><div class="mini-list">${reviews.slice(0, 6).map((x) => `
      <div class="mini-item"><div><span class="stars">${"★".repeat(x.stars)}</span> <b>${esc(x.fromName)}</b><small>${esc(x.comment || "")}</small></div></div>`).join("") || `<small>None</small>`}</div></section>
    <section><h3>Reports against (${reports.length})</h3><div class="mini-list">${reports.map((x) => `
      <div class="mini-item"><div><b>${esc(x.reason)}</b><small>${esc(x.details || "")} · from ${esc(x.fromName)}</small></div><span class="pill ${x.status === "closed" ? "grey" : "red"}">${esc(x.status || "open")}</span></div>`).join("") || `<small>None</small>`}</div></section>`;
  bindDrawer();

  loadPrivate(uid).then((p) => {
    if (token !== drawerToken) return;
    $("#pvPhone").textContent = prettyPhone(p.phone);
    $("#pvPay").textContent = p.payout?.number ? `${payLabel(p.payout.method)} ${p.payout.number}${p.payout.title ? ` (${p.payout.title})` : ""}` : "Cash only";
  });
  $("#sus")?.addEventListener("click", async () => {
    const note = await ask("Suspend account", `${u.name} will see "Account suspended" and cannot post or book rides.`, { placeholder: "Reason (shown to the user)", okLabel: "Suspend", required: true });
    if (note === null) return;
    try { await updateDoc(doc(db, "users", uid), { status: "suspended", statusNote: note }); toast("Account suspended."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
  $("#unsus")?.addEventListener("click", async () => {
    try { await updateDoc(doc(db, "users", uid), { status: "active", statusNote: "" }); toast("Account active again."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
  $("#ver")?.addEventListener("click", async () => {
    try { await updateDoc(doc(db, "users", uid), { idVerified: true }); toast("ID badge given."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
  $("#unver")?.addEventListener("click", async () => {
    try { await updateDoc(doc(db, "users", uid), { idVerified: false }); toast("ID badge removed."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
}

function drawRide(id) {
  const r = data.rides.get(id);
  const d = $("#drawer");
  if (!r) { d.innerHTML = `${closeBtn}<h2>Ride</h2><div class="empty">This ride was deleted.</div>`; return bindDrawer(); }
  const bks = [...data.bookings.values()].filter((b) => b.rideId === id);
  const state = rideState(r);
  const gmaps = (g) => (g ? `https://www.google.com/maps?q=${g.latitude},${g.longitude}` : "");
  d.innerHTML = `${closeBtn}
    <h2>${esc(r.from)} → ${esc(r.to)}</h2>
    <p>${statePill(state)} <span class="pill grey">${vehicleType(r) === "bike" ? "🏍 Bike" : "🚗 Car"}</span></p>
    <section><dl class="kv">
      <dt>Departs</dt><dd>${esc(fmtDT(rideWhen(r)))}</dd>
      <dt>Driver</dt><dd><a href="#" data-user="${esc(r.driverId)}">${esc(r.driverName)}</a></dd>
      <dt>Vehicle</dt><dd>${esc(r.vehicle)}</dd>
      <dt>Fare</dt><dd>${esc(rs(r.pricePerSeat))} per seat</dd>
      <dt>Seats</dt><dd>${esc(r.seatsLeft)} left of ${esc(r.seatsTotal ?? r.seatsLeft)}</dd>
      <dt>Preferences</dt><dd>${esc((r.prefs || []).map(prefLabel).join(", ") || "None")}</dd>
      <dt>Posted</dt><dd>${esc(fmtDT(toDate(r.createdAt)))}</dd>
      ${r.fromGeo ? `<dt>Pickup</dt><dd><a href="${gmaps(r.fromGeo)}" target="_blank" rel="noopener">Open in maps ↗</a></dd>` : ""}
      ${r.toGeo ? `<dt>Drop-off</dt><dd><a href="${gmaps(r.toGeo)}" target="_blank" rel="noopener">Open in maps ↗</a></dd>` : ""}
      ${r.cancelReason ? `<dt>Cancel reason</dt><dd>${esc(r.cancelReason)}</dd>` : ""}
    </dl></section>
    <section><h3>Riders (${bks.length})</h3><div class="mini-list">${bks.map((b) => `
      <a class="mini-item" href="#" data-booking="${esc(b.id)}" style="text-decoration:none;color:inherit">
        <div><b>${esc(b.passengerName)}</b><small>${esc(payLabel(b.payMethod))}${b.status === "cancelled" ? " · cancelled by rider" : ""}</small></div>${payPill(b)}</a>`).join("") || `<small>No bookings.</small>`}</div></section>
    <section><h3>Actions</h3><div class="actions">
      ${state === "upcoming" ? `<button class="btn danger sm" id="rideCancel">Cancel ride</button>` : ""}
      <button class="btn danger ghost sm" id="rideDelete">Delete ride</button>
    </div><small style="color:var(--slate);display:block;margin-top:8px">Cancelling keeps the ride in everyone's history. Booked riders see it as cancelled in the app.</small></section>`;
  bindDrawer();
  $("#rideCancel")?.addEventListener("click", async () => {
    const reason = await ask("Cancel this ride", "Riders see this reason in the app.", { value: "Removed by the UniPool team", okLabel: "Cancel ride", required: true });
    if (reason === null) return;
    try { await updateDoc(doc(db, "rides", id), { status: "cancelled", cancelReason: reason, cancelledAt: serverTimestamp() }); toast("Ride cancelled."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
  $("#rideDelete").addEventListener("click", async () => {
    if (!(await confirmBox("Delete ride?", "It is removed for everyone, including history. This cannot be undone.", "Delete"))) return;
    try { await deleteDoc(doc(db, "rides", id)); closeDrawer(); toast("Ride deleted."); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
}
const prefLabel = (p) => ({ women: "Women only", ac: "AC", nosmoke: "No smoking", luggage: "Luggage OK", quiet: "Quiet ride" })[p] || p;

async function chatHtml(bookingId, b) {
  try {
    const snap = await getDocs(query(collection(db, "bookings", bookingId, "messages"), orderBy("at")));
    if (snap.empty) return `<small>No messages.</small>`;
    return snap.docs.map((m) => {
      const x = m.data();
      const fromDriver = x.from === b.driverId;
      return `<div class="bubble ${fromDriver ? "right" : ""}"><small>${esc(fromDriver ? (b.driverName || "Driver") : b.passengerName)} · ${esc(fmtTime(toDate(x.at)))}${x.read ? " ✓✓" : ""}</small>${esc(x.text)}</div>`;
    }).join("");
  } catch (e) {
    return `<small>Could not load chat (${esc(e.code || e.message)}).</small>`;
  }
}

function drawBooking(id, token) {
  const b = data.bookings.get(id);
  const d = $("#drawer");
  if (!b) { d.innerHTML = `${closeBtn}<h2>Booking</h2><div class="empty">Not found.</div>`; return bindDrawer(); }
  const ride = data.rides.get(b.rideId);
  d.innerHTML = `${closeBtn}
    <h2>${esc(b.route || "Booking")}</h2>
    <p>${statePill(bookingState(b))} ${payPill(b)}</p>
    <section><dl class="kv">
      <dt>Rider</dt><dd><a href="#" data-user="${esc(b.passengerId)}">${esc(b.passengerName)}</a></dd>
      <dt>Driver</dt><dd><a href="#" data-user="${esc(b.driverId)}">${esc(b.driverName || userName(b.driverId))}</a></dd>
      <dt>Ride</dt><dd>${ride ? `<a href="#" data-ride="${esc(ride.id)}">${esc(fmtDT(rideWhen(ride)))}</a>` : "Deleted"}</dd>
      <dt>Booked</dt><dd>${esc(fmtDT(toDate(b.createdAt)))}</dd>
      <dt>Fare</dt><dd>${b.pricePerSeat ? esc(rs(b.pricePerSeat)) : "—"} · ${esc(payLabel(b.payMethod))}</dd>
      ${b.paidAt ? `<dt>Paid</dt><dd>${esc(fmtDT(toDate(b.paidAt)))}</dd>` : ""}
      ${b.refundedAt ? `<dt>Refunded</dt><dd>${esc(fmtDT(toDate(b.refundedAt)))}</dd>` : ""}
      ${b.status === "cancelled" ? `<dt>Cancelled by</dt><dd>${esc(b.cancelledBy || "—")}${b.cancelReason ? `: ${esc(b.cancelReason)}` : ""}</dd>` : ""}
    </dl></section>
    <section><h3>Chat</h3><div class="chat" id="chatBox"><small>Loading…</small></div></section>`;
  bindDrawer();
  chatHtml(id, b).then((h) => { if (token === drawerToken && $("#chatBox")) $("#chatBox").innerHTML = h; });
}

function drawReport(id, token) {
  const r = data.reports.get(id);
  const d = $("#drawer");
  if (!r) { d.innerHTML = `${closeBtn}<h2>Report</h2><div class="empty">Not found.</div>`; return bindDrawer(); }
  const target = data.users.get(r.against);
  const b = r.bookingId ? data.bookings.get(r.bookingId) : null;
  const status = r.status || "open";
  d.innerHTML = `${closeBtn}
    <h2>🚩 ${esc(r.reason)}</h2>
    <p><span class="pill ${status === "closed" ? "grey" : status === "reviewing" ? "amber" : "red"}">${esc(status)}</span></p>
    <section><dl class="kv">
      <dt>Against</dt><dd><a href="#" data-user="${esc(r.against)}">${esc(r.againstName)}</a> ${target?.status === "suspended" ? `<span class="pill red">Suspended</span>` : ""}</dd>
      <dt>From</dt><dd><a href="#" data-user="${esc(r.from)}">${esc(r.fromName)}</a></dd>
      <dt>When</dt><dd>${esc(fmtDT(toDate(r.createdAt)))}</dd>
      <dt>Details</dt><dd>${esc(r.details || "—")}</dd>
      ${b ? `<dt>Trip</dt><dd><a href="#" data-booking="${esc(b.id)}">${esc(b.route)}</a></dd>` : ""}
    </dl></section>
    ${b ? `<section><h3>Chat on this trip</h3><div class="chat" id="chatBox"><small>Loading…</small></div></section>` : ""}
    <section><h3>Actions</h3><div class="actions">
      ${status !== "reviewing" ? `<button class="btn ghost sm" data-st="reviewing">Mark reviewing</button>` : ""}
      ${status !== "closed" ? `<button class="btn sm" data-st="closed">Close report</button>` : `<button class="btn ghost sm" data-st="open">Reopen</button>`}
      ${target && target.status !== "suspended" ? `<button class="btn danger sm" id="repSus">Suspend ${esc(r.againstName.split(" ")[0])}</button>` : ""}
    </div></section>`;
  bindDrawer();
  if (b) chatHtml(b.id, b).then((h) => { if (token === drawerToken && $("#chatBox")) $("#chatBox").innerHTML = h; });
  $$("[data-st]", d).forEach((btn) => btn.addEventListener("click", async () => {
    try { await updateDoc(doc(db, "reports", id), { status: btn.dataset.st, updatedAt: serverTimestamp() }); toast(`Report ${btn.dataset.st}.`); }
    catch (e) { toast(`Failed: ${e.code || e.message}`); }
  }));
  $("#repSus")?.addEventListener("click", async () => {
    const note = await ask("Suspend account", `${r.againstName} cannot post or book rides until unsuspended.`, { value: `Reported: ${r.reason}`, okLabel: "Suspend", required: true });
    if (note === null) return;
    try {
      await updateDoc(doc(db, "users", r.against), { status: "suspended", statusNote: note });
      await updateDoc(doc(db, "reports", id), { status: "closed", updatedAt: serverTimestamp() });
      toast("User suspended and report closed.");
    } catch (e) { toast(`Failed: ${e.code || e.message}`); }
  });
}

function zoom(src) {
  const lb = $("#lightbox");
  $("img", lb).src = src;
  lb.classList.add("open");
}

// ---------------------------------------------------------------------
// Auth
// ---------------------------------------------------------------------
function show(which) {
  $("#loginView").hidden = which !== "login";
  $("#deniedView").hidden = which !== "denied";
  $("#appView").hidden = which !== "app";
}

function friendlyAuthError(e) {
  return ({
    "auth/invalid-credential": "Wrong email or password.",
    "auth/wrong-password": "Wrong email or password.",
    "auth/user-not-found": "Wrong email or password.",
    "auth/too-many-requests": "Too many tries. Please wait a little.",
    "auth/popup-closed-by-user": "Sign-in window closed.",
    "auth/network-request-failed": "No internet connection.",
  })[e.code] || e.message;
}

$("#loginForm").addEventListener("submit", async (e) => {
  e.preventDefault();
  const btn = $("#loginBtn");
  btn.disabled = true;
  $("#loginErr").classList.remove("show");
  try {
    await signInWithEmailAndPassword(auth, $("#email").value.trim(), $("#password").value);
  } catch (err) {
    $("#loginErr").textContent = friendlyAuthError(err);
    $("#loginErr").classList.add("show");
  } finally { btn.disabled = false; }
});
$("#googleBtn").addEventListener("click", async () => {
  try { await signInWithPopup(auth, new GoogleAuthProvider()); }
  catch (err) { $("#loginErr").textContent = friendlyAuthError(err); $("#loginErr").classList.add("show"); }
});
const doSignOut = () => signOut(auth);
$("#logoutBtn").addEventListener("click", doSignOut);
$("#deniedOut").addEventListener("click", doSignOut);
$("#reloadBtn").addEventListener("click", () => location.reload());
$("#copyUid").addEventListener("click", () => navigator.clipboard?.writeText($("#deniedUid").textContent).then(() => toast("UID copied.")));

onAuthStateChanged(auth, async (user) => {
  stopData();
  closeDrawer();
  if (!user) return show("login");
  let isAdmin = false;
  try { isAdmin = (await getDoc(doc(db, "admins", user.uid))).exists(); } catch { isAdmin = false; }
  if (!isAdmin) {
    $("#deniedEmail").textContent = user.email || "this account";
    $("#deniedUid").textContent = user.uid;
    return show("denied");
  }
  $("#meName").textContent = user.displayName || "Admin";
  $("#meEmail").textContent = user.email || "";
  $("#meAvatar").textContent = initials(user.displayName || user.email);
  show("app");
  startData();
  render();
});

// ---------------------------------------------------------------------
// Shell UI
// ---------------------------------------------------------------------
window.addEventListener("hashchange", () => { $("#sidebar").classList.remove("open"); render(); });
$("#drawerBg").addEventListener("click", closeDrawer);
document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") { closeDrawer(); $("#lightbox").classList.remove("open"); }
});
$("#lightbox").addEventListener("click", () => $("#lightbox").classList.remove("open"));
$("#menuBtn").addEventListener("click", () => $("#sidebar").classList.toggle("open"));
$("#themeToggle").addEventListener("click", () => {
  const root = document.documentElement;
  const dark = root.dataset.theme === "dark" || (!root.dataset.theme && matchMedia("(prefers-color-scheme: dark)").matches);
  root.dataset.theme = dark ? "light" : "dark";
  try { localStorage.setItem("theme", root.dataset.theme); } catch {}
  render();
});
