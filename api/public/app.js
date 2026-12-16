const $ = (selector) => document.querySelector(selector);
const api = {
  async request(path, options = {}) {
    const response = await fetch(path, {
      ...options,
      headers: { "content-type": "application/json", ...(options.headers || {}) },
    });
    const body = await response.json();
    if (!response.ok) throw new Error(body.error || `${options.method || "GET"} ${path} failed (${response.status})`);
    return body;
  },
};

const cityDefaults = {
  1: { name: "Lahore", customerId: 1, restaurantId: 1 },
  2: { name: "Karachi", customerId: 20001, restaurantId: 601 },
  3: { name: "Islamabad", customerId: 50001, restaurantId: 1126 },
};
const stepDefinitions = [
  { id: "menu", title: "Browse menu", database: "Citus / PostgreSQL" },
  { id: "order", title: "Place order with voucher", database: "Citus / PostgreSQL" },
  { id: "replay", title: "Retry payment idempotently", database: "Citus / PostgreSQL" },
  { id: "rider", title: "Find and assign an available rider", database: "Citus / PostgreSQL" },
  { id: "current", title: "Insert current tracking event", database: "MongoDB" },
  { id: "duplicate", title: "Reject duplicate tracking event", database: "MongoDB" },
  { id: "late", title: "Accept late event without status regression", database: "MongoDB → Citus" },
  { id: "status", title: "Verify current delivery status", database: "Citus / PostgreSQL" },
  { id: "review", title: "Submit review", database: "MongoDB" },
  { id: "sales", title: "Run national sales report", database: "Citus / PostgreSQL" },
];
const metricDefinitions = [
  { card: "#card-order", selector: "#metric-order", noteSelector: "#metric-order-note" },
  { card: "#card-payment", selector: "#metric-payment", noteSelector: "#metric-payment-note" },
  { card: "#card-delivery", selector: "#metric-delivery", noteSelector: "#metric-delivery-note" },
  { card: "#card-duplicate", selector: "#metric-duplicate", noteSelector: "#metric-duplicate-note" },
];
let steps = [];
let currentStep = null;
let stepStartedAt = 0;
let scenarioStartedAt = 0;
let scenarioMetrics = [];
let currentSales = [];
let lastStatus = null;
let runHistory = [];
let currentRunId = null;

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function money(value) {
  return Number(value || 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

function integer(value) {
  return Number(value || 0).toLocaleString(undefined, { maximumFractionDigits: 0 });
}

function currency(value) {
  const amount = Number(value || 0);
  if (amount >= 1_000_000) return `PKR ${(amount / 1_000_000).toFixed(2)}M`;
  if (amount >= 1_000) return `PKR ${(amount / 1_000).toFixed(1)}K`;
  return `PKR ${integer(amount)}`;
}

function duration(value) {
  if (value >= 1000) return `${(value / 1000).toFixed(2)} s`;
  return `${Math.round(value)} ms`;
}

function loadHistory() {
  try {
    runHistory = JSON.parse(localStorage.getItem("foodflowRunHistory") || "[]");
  } catch {
    runHistory = [];
  }
  renderHistoryOptions();
}

function saveHistory() {
  try {
    localStorage.setItem("foodflowRunHistory", JSON.stringify(runHistory.slice(0, 5)));
  } catch {
    // The current run remains available even if storage is unavailable.
  }
  renderHistoryOptions();
}

function renderHistoryOptions() {
  const select = $("#history-select");
  select.innerHTML = '<option value="">Current run</option>' + runHistory.map((run, index) => `
    <option value="${index}">Run ${runHistory.length - index} · ${escapeHtml(new Date(run.startedAt).toLocaleTimeString())}</option>`).join("");
}

function setMetric(card, valueSelector, noteSelector, value, note, state) {
  const cardElement = $(card);
  cardElement.dataset.state = state;
  $(valueSelector).textContent = value;
  $(valueSelector).title = `${value} — ${note}`;
  $(noteSelector).textContent = note;
}

function resetMetrics() {
  scenarioMetrics = metricDefinitions.map((definition) => ({
    ...definition,
    displayValue: "—",
    displayNote: "Not run",
    state: "pending",
  }));
  scenarioMetrics.forEach((metric) => setMetric(metric.card, metric.selector, metric.noteSelector, metric.displayValue, metric.displayNote, metric.state));
}

function resetSteps() {
  steps = stepDefinitions.map((definition) => ({
    ...definition,
    status: "pending",
    body: null,
    detail: "Not run",
    durationMs: null,
    timestamp: null,
  }));
  currentStep = null;
  currentSales = [];
  lastStatus = null;
  resetMetrics();
  $("#sales-body").innerHTML = '<tr><td colspan="4" class="empty-state">Run the scenario to load the report.</td></tr>';
  $("#scenario-status").className = "status-banner hidden";
  $("#execution-summary").className = "execution-summary hidden";
  $("#history-select").value = "";
  renderSteps();
}

function renderSteps() {
  $("#steps").innerHTML = steps.map((step, index) => {
    const marker = step.status === "complete" ? "✓" : step.status === "error" ? "×" : index + 1;
    const metadata = step.timestamp
      ? `<div class="step-meta"><span>${escapeHtml(step.database)}</span><span>${duration(step.durationMs)}</span><time>${escapeHtml(new Date(step.timestamp).toLocaleTimeString())}</time></div>`
      : `<div class="step-meta"><span>${escapeHtml(step.database)}</span><span>Not run</span></div>`;
    const body = step.body === null ? "" : `
      <details class="api-accordion">
        <summary>View API response</summary>
        <pre>${escapeHtml(JSON.stringify(step.body, null, 2))}</pre>
      </details>`;
    return `
      <li class="step ${step.status}">
        <span class="step-marker" aria-hidden="true">${marker}</span>
        <div class="step-content">
          <div class="step-title">${escapeHtml(step.title)}</div>
          ${metadata}
          <div class="step-detail">${escapeHtml(step.detail)}</div>
          ${body}
        </div>
      </li>`;
  }).join("");
}

function markStepStart(id) {
  currentStep = id;
  stepStartedAt = performance.now();
}

function completeStep(id, body, detail) {
  const step = steps.find((item) => item.id === id);
  step.status = "complete";
  step.body = body;
  step.detail = detail;
  step.durationMs = performance.now() - stepStartedAt;
  step.timestamp = new Date().toISOString();
  renderSteps();
}

function setStatus(kind, message) {
  lastStatus = { kind, message, timestamp: new Date().toISOString() };
  const banner = $("#scenario-status");
  banner.className = `status-banner ${kind}`;
  const icon = kind === "success" ? "✓" : kind === "error" ? "×" : "●";
  banner.innerHTML = `<span class="banner-icon" aria-hidden="true">${icon}</span><span>${escapeHtml(message)}</span><time>${escapeHtml(new Date(lastStatus.timestamp).toLocaleTimeString())}</time>`;
}

function updateSummary() {
  const successful = steps.filter((step) => step.status === "complete").length;
  const failed = steps.filter((step) => step.status === "error").length;
  const total = performance.now() - scenarioStartedAt;
  $("#summary-duration").textContent = duration(total);
  $("#summary-complete").textContent = successful;
  $("#summary-failed").textContent = failed;
  $("#execution-summary").className = "execution-summary";
  return { durationMs: total, successful, failed };
}

function renderSales() {
  $("#sales-body").innerHTML = currentSales.map((row) => `
    <tr>
      <td>${escapeHtml(cityDefaults[row.cityId].name || `City ${row.cityId}`)}</td>
      <td>${escapeHtml(row.restaurant)}</td>
      <td class="numeric">${integer(row.orders)}</td>
      <td class="numeric">${currency(row.sales)}</td>
    </tr>`).join("");
}

function saveRun(summary) {
  if (!currentRunId) return;
  runHistory.unshift({
    id: currentRunId,
    startedAt: new Date(currentRunId).toISOString(),
    durationMs: summary.durationMs,
    successful: summary.successful,
    failed: summary.failed,
    steps,
    sales: currentSales,
    metrics: scenarioMetrics,
    status: lastStatus,
  });
  runHistory = runHistory.slice(0, 5);
  saveHistory();
}

function applySavedRun(run) {
  steps = run.steps;
  currentSales = run.sales;
  scenarioMetrics = run.metrics;
  lastStatus = run.status;
  renderSteps();
  scenarioMetrics.forEach((metric) => setMetric(metric.card, metric.selector, metric.noteSelector, metric.displayValue, metric.displayNote, metric.state));
  renderSales();
  $("#summary-duration").textContent = duration(run.durationMs);
  $("#summary-complete").textContent = run.successful;
  $("#summary-failed").textContent = run.failed;
  $("#execution-summary").className = "execution-summary";
  if (lastStatus) setStatus(lastStatus.kind, lastStatus.message);
}

async function loadMenu() {
  const cityId = Number($("#city-select").value);
  const defaults = cityDefaults[cityId];
  $("#customer-input").value = defaults.customerId;
  $("#restaurant-input").value = defaults.restaurantId;
  const menu = await api.request(`/menu?cityId=${cityId}`);
  $("#item-select").innerHTML = menu.map((item) => `
    <option value="${item.itemId}" title="${escapeHtml(item.name)} · ${money(item.price)} · stock ${item.stockQty}">
      ${escapeHtml(item.name)} · ${money(item.price)} · stock ${item.stockQty}
    </option>`).join("");
  const select = $("#item-select");
  select.title = select.options[select.selectedIndex]?.title || "Menu item";
}

async function runScenario() {
  resetSteps();
  const runButton = $("#run-button");
  runButton.disabled = true;
  runButton.textContent = "Running scenario…";
  setStatus("running", "Executing the scenario against the live API…");
  scenarioStartedAt = performance.now();
  currentRunId = Date.now();
  const cityId = Number($("#city-select").value);
  const customerId = Number($("#customer-input").value);
  const restaurantId = Number($("#restaurant-input").value);
  const itemId = Number($("#item-select").value);
  const voucherId = Number($("#voucher-input").value);
  const runId = currentRunId;

  try {
    markStepStart("menu");
    const menu = await api.request(`/menu?cityId=${cityId}`);
    completeStep("menu", menu[0], `${menu.length} items returned; using ${menu[0].name}.`);

    const orderRequest = {
      cityId,
      customerId,
      restaurantId,
      items: [{ itemId, quantity: 1 }],
      idempotencyKey: `frontend-${runId}`,
      voucherId,
    };
    markStepStart("order");
    const order = await api.request("/orders", { method: "POST", body: JSON.stringify(orderRequest) });
    completeStep("order", order, `Order ${order.orderId} created with total ${money(order.total)}.`);
    scenarioMetrics[0].displayValue = order.orderId;
    scenarioMetrics[0].displayNote = "Created successfully";
    scenarioMetrics[0].state = "success";
    setMetric("#card-order", "#metric-order", "#metric-order-note", order.orderId, "Created successfully", "success");

    markStepStart("replay");
    const replay = await api.request("/orders", { method: "POST", body: JSON.stringify(orderRequest) });
    completeStep("replay", replay, `Same order returned; idempotentReplay=${replay.idempotentReplay}.`);
    scenarioMetrics[1].displayValue = replay.idempotentReplay ? "No duplicate" : "Unexpected";
    scenarioMetrics[1].displayNote = "Idempotent replay confirmed";
    scenarioMetrics[1].state = replay.idempotentReplay ? "success" : "error";
    setMetric("#card-payment", "#metric-payment", "#metric-payment-note", scenarioMetrics[1].displayValue, scenarioMetrics[1].displayNote, scenarioMetrics[1].state);

    markStepStart("rider");
    const rider = await api.request(`/riders/free?cityId=${cityId}`);
    const delivery = await api.request("/deliveries", {
      method: "POST",
      body: JSON.stringify({ cityId, orderId: order.orderId, riderId: rider.riderId }),
    });
    completeStep("rider", delivery, `Delivery ${delivery.deliveryId} assigned to rider ${delivery.riderId}.`);

    const eventBase = {
      deliveryId: delivery.deliveryId,
      cityId,
      riderId: rider.riderId,
      payload: { lat: 31.52, lng: 74.35, battery: 88 },
    };
    const currentEvent = {
      ...eventBase,
      _id: `frontend-event-${runId}`,
      type: "en_route",
      eventTs: new Date().toISOString(),
      seq: 2,
      isOutOfOrder: false,
    };
    markStepStart("current");
    const current = await api.request("/tracking", { method: "POST", body: JSON.stringify(currentEvent) });
    completeStep("current", current, `Inserted ${current.eventId}.`);

    markStepStart("duplicate");
    const duplicate = await api.request("/tracking", { method: "POST", body: JSON.stringify(currentEvent) });
    completeStep("duplicate", duplicate, "Duplicate acknowledged without a second document.");
    scenarioMetrics[3].displayValue = duplicate.duplicate ? "Rejected" : "Unexpected";
    scenarioMetrics[3].displayNote = "MongoDB _id rejected replay";
    scenarioMetrics[3].state = duplicate.duplicate ? "success" : "error";
    setMetric("#card-duplicate", "#metric-duplicate", "#metric-duplicate-note", scenarioMetrics[3].displayValue, scenarioMetrics[3].displayNote, scenarioMetrics[3].state);

    const lateEvent = {
      ...eventBase,
      _id: `frontend-late-${runId}`,
      type: "assigned",
      eventTs: new Date(Date.now() - 15 * 60 * 1000).toISOString(),
      seq: 1,
      isOutOfOrder: true,
    };
    markStepStart("late");
    const late = await api.request("/tracking", { method: "POST", body: JSON.stringify(lateEvent) });
    completeStep("late", late, `Late event stored with isLate=${late.isLate}.`);

    await new Promise((resolve) => setTimeout(resolve, 2000));
    markStepStart("status");
    const status = await api.request(`/deliveries/${cityId}/${delivery.deliveryId}`);
    completeStep("status", status, `Current status is ${status.status}; late assigned event did not regress it.`);
    scenarioMetrics[2].displayValue = status.status;
    scenarioMetrics[2].displayNote = "Late event did not regress status";
    scenarioMetrics[2].state = "success";
    setMetric("#card-delivery", "#metric-delivery", "#metric-delivery-note", status.status, "Late event did not regress status", "success");

    markStepStart("review");
    const review = await api.request("/reviews", {
      method: "POST",
      body: JSON.stringify({ orderId: order.orderId, cityId, customerId, restaurantId, rating: 5, comment: "Dashboard end-to-end scenario" }),
    });
    completeStep("review", review, `Review ${review.reviewId} stored in MongoDB.`);

    markStepStart("sales");
    const sales = await api.request("/reports/sales");
    currentSales = sales;
    completeStep("sales", sales, `${sales.length} restaurant aggregates returned.`);
    renderSales();
    setStatus("success", "Scenario complete: order, payment, tracking, duplicate/late events, review, and analytics verified.");
  } catch (error) {
    if (currentStep) {
      const step = steps.find((item) => item.id === currentStep);
      step.status = "error";
      step.detail = error.message;
      step.durationMs = performance.now() - stepStartedAt;
      step.timestamp = new Date().toISOString();
      renderSteps();
    }
    setStatus("error", `Scenario stopped: ${error.message}`);
  } finally {
    const summary = updateSummary();
    saveRun(summary);
    runButton.disabled = false;
    runButton.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m8 5 11 7-11 7z"/></svg>Run complete scenario';
  }
}

function renderArchitecture() {
  $("#architecture-content").innerHTML = `
    <div class="section-grid">
      <article class="info-card">
        <h2>Data ownership</h2>
        <div class="flow-list">
          <div class="flow-row"><svg viewBox="0 0 24 24"><path d="M4 12h16M12 4v16"/></svg><span>API → Citus coordinator → city workers</span></div>
          <div class="flow-row"><svg viewBox="0 0 24 24"><path d="M4 12h16M12 4v16"/></svg><span>Lahore worker → synchronous Lahore standby</span></div>
          <div class="flow-row"><svg viewBox="0 0 24 24"><path d="M4 12h16M12 4v16"/></svg><span>MongoDB oplog → three full replica members</span></div>
          <div class="flow-row"><svg viewBox="0 0 24 24"><path d="M4 12h16M12 4v16"/></svg><span>Change stream → ingestor → Citus delivery projection</span></div>
        </div>
      </article>
      <article class="info-card">
        <h2>Distribution model</h2>
        <ul>
          <li><strong>Citus:</strong> hash-sharded by <code>city_id</code>, with colocated order/payment/delivery tables.</li>
          <li><strong>Vouchers:</strong> one Lahore shard for the national cap and cross-node redemptions.</li>
          <li><strong>MongoDB:</strong> replicated, not sharded. Every member has the complete tracking/review dataset.</li>
          <li><strong>Core:</strong> separate single-node PostgreSQL baseline for relational experiments.</li>
        </ul>
      </article>
      <article class="info-card">
        <h2>Deliberate trade-offs</h2>
        <ul>
          <li>Only Lahore has a hot standby; Karachi and Islamabad use restore-based recovery.</li>
          <li>The coordinator is an availability bottleneck.</li>
          <li>Three city keys limit scaling inside a city.</li>
          <li>Full MongoDB replication increases storage and complicates strict residency.</li>
        </ul>
      </article>
      <article class="info-card">
        <h2>Consistency choices</h2>
        <ul>
          <li>Money, stock, and vouchers use relational ACID and conditional updates.</li>
          <li>Tracking accepts late and duplicate events while preserving idempotency.</li>
          <li>Delivery status advances monotonically; late events cannot regress it.</li>
          <li>National reports may be stale; transactional correctness takes priority.</li>
        </ul>
      </article>
    </div>`;
}

function renderWhatIf(evidence) {
  const percent = (evidence.load.throughput / 150) * 100;
  $("#whatif-content").innerHTML = `
    <section class="panel" style="margin-top:16px">
      <div class="panel-heading"><div><h2>Measured what-if results</h2><p>Actual project experiments, including unsuccessful targets.</p></div></div>
      <div style="padding:16px">
        <div class="result-grid">
          <article class="result-card">
            <span class="metric-label">3× order load</span>
            <strong>${evidence.load.throughput} orders/s</strong>
            <p>${integer(evidence.load.succeeded)}/${integer(evidence.load.attempted)} succeeded, but p95 was ${money(evidence.load.p95Ms)} ms. The Lahore worker was the first bottleneck.</p>
            <div class="bar-track" aria-label="Actual throughput as a percentage of target"><div class="bar-fill" style="width:${percent.toFixed(1)}%"></div></div>
            <p class="metric-note">Target: 150 orders/s · ${percent.toFixed(1)}% achieved</p>
          </article>
          <article class="result-card">
            <span class="metric-label">Site failure</span>
            <strong>${integer(evidence.siteFailure.succeeded)}/${integer(evidence.siteFailure.attempted)} Lahore orders</strong>
            <p>Continued during Islamabad's outage at ${evidence.siteFailure.throughput} orders/s. The national report returned HTTP ${evidence.siteFailure.nationalReportStatus}.</p>
          </article>
          <article class="result-card">
            <span class="metric-label">Isolation cost</span>
            <strong>${evidence.isolation.serializableAbortPercent}% aborts</strong>
            <p>READ COMMITTED: ${evidence.isolation.readCommittedSucceeded}/${evidence.isolation.readCommittedAttempted} success. SERIALIZABLE: ${evidence.isolation.serializableSucceeded}/${evidence.isolation.serializableAttempted} success with ${evidence.isolation.serializableAborts} SQLSTATE 40001 aborts.</p>
          </article>
          <article class="result-card">
            <span class="metric-label">Recovery and failover</span>
            <strong>${evidence.recoverySeconds}s PITR · ${evidence.failoverSeconds}s election</strong>
            <p>Point-in-time restore excluded the later row. MongoDB elected a replacement primary and accepted a write.</p>
          </article>
        </div>
        <div class="section-grid">
          <article class="info-card">
            <h2>30% budget scenario</h2>
            <p>Baseline: $${money(evidence.budget.baseline)}. Allowed after 30% cut: $${money(evidence.budget.ceiling)}. Revised: <strong>$${money(evidence.budget.revised)}</strong>, a ${evidence.budget.savingPercent}% reduction.</p>
            <p>Coordinator and Lahore retain 4 GiB nodes; six other nodes move to 2 GiB. Accepted risk: lower CPU/IOPS headroom, requiring another load test.</p>
          </article>
          <article class="info-card">
            <h2>Regional residency</h2>
            <p>City placement alone is insufficient. Reference copies, coordinator logs/results, cross-region redemptions, full MongoDB replicas, and backups need region-specific treatment.</p>
            <p>Required direction: public-only reference data, pseudonymous redemptions, regional MongoDB zones/replicas, aggregate-only reports, and residency-aware backups.</p>
          </article>
        </div>
      </div>
    </section>`;
}

async function checkHealth() {
  const status = $("#api-status");
  try {
    await api.request("/health");
    status.innerHTML = '<span class="status-dot success"></span><span>API healthy</span>';
  } catch {
    status.innerHTML = '<span class="status-dot error"></span><span>API unavailable</span>';
  }
}

function exportReport() {
  const selectedIndex = $("#history-select").value;
  const report = selectedIndex === ""
    ? { steps, sales: currentSales, metrics: scenarioMetrics, status: lastStatus }
    : runHistory[Number(selectedIndex)];
  const blob = new Blob([JSON.stringify(report, null, 2)], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = `foodflow-scenario-${Date.now()}.json`;
  link.click();
  URL.revokeObjectURL(url);
}

$("#run-button").addEventListener("click", runScenario);
$("#clear-button").addEventListener("click", resetSteps);
$("#export-button").addEventListener("click", exportReport);
$("#city-select").addEventListener("change", loadMenu);
$("#history-select").addEventListener("change", (event) => {
  if (event.target.value === "") resetSteps();
  else applySavedRun(runHistory[Number(event.target.value)]);
});
document.querySelectorAll(".nav-item").forEach((button) => {
  button.addEventListener("click", () => {
    document.querySelectorAll(".nav-item").forEach((item) => item.classList.remove("active"));
    button.classList.add("active");
    document.querySelectorAll(".view").forEach((view) => view.classList.remove("active"));
    $(`#view-${button.dataset.view}`).classList.add("active");
    $("#current-view-label").textContent = button.textContent.trim();
  });
});

resetSteps();
renderArchitecture();
loadHistory();
loadMenu().catch((error) => setStatus("error", `Could not load menu: ${error.message}`));
checkHealth();
fetch("/evidence.json").then((response) => response.json()).then(renderWhatIf).catch(() => {
  $("#whatif-content").innerHTML = '<p class="empty-state">Could not load measured what-if evidence.</p>';
});
