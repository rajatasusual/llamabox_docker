(() => {
  const state = { documents: [], filter: "all", query: "", toastTimer: null };
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];

  function node(tag, className, text) {
    const item = document.createElement(tag);
    if (className) item.className = className;
    if (text !== undefined) item.textContent = text;
    return item;
  }

  async function request(url, options = {}) {
    const response = await fetch(url, {
      ...options,
      headers: { "Content-Type": "application/json", ...(options.headers || {}) }
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(data.error || data.message || ("Request failed (" + response.status + ")"));
    return data;
  }

  function displayDate(value) {
    if (!value) return "No date";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return value;
    return new Intl.DateTimeFormat(undefined, { month: "short", day: "numeric", year: "numeric" }).format(date);
  }

  function typeName(document) {
    return document.source_type === "page" ? "Page" : "Snippet";
  }

  function docRow(document) {
    const row = node("button", "document-row");
    row.type = "button";
    row.addEventListener("click", () => openDocument(document.id));

    const icon = node("span", "doc-icon " + (document.source_type === "snippet" ? "snippet" : ""), document.source_type === "page" ? "▧" : "✳");
    icon.setAttribute("aria-hidden", "true");
    const details = node("span", "doc-details");
    details.append(node("span", "doc-title", document.title || "Untitled"));
    details.append(node("span", "doc-subtitle", document.url || (typeName(document) + " · " + String(document.content || "").slice(0, 100))));
    const date = node("span", "doc-date", displayDate(document.date || document.pipeline_updated_at));
    const stage = node("span", "stage-chip " + (document.pipeline_stage || ""), document.pipeline_stage || "queued");
    const arrow = node("span", "doc-arrow", "↗");
    row.append(icon, details, date, stage, arrow);
    return row;
  }

  function filteredDocuments() {
    const query = state.query.trim().toLocaleLowerCase();
    return state.documents.filter((document) => {
      const matchesType = state.filter === "all" || (document.source_type || "snippet") === state.filter;
      const matchesQuery = !query || [document.title, document.url, document.content]
        .some((value) => String(value || "").toLocaleLowerCase().includes(query));
      return matchesType && matchesQuery;
    });
  }

  function renderDocuments() {
    const total = state.documents.length;
    const pages = state.documents.filter((item) => item.source_type === "page").length;
    const snippets = total - pages;
    $("#nav-count").textContent = total;
    $("#stat-total").textContent = total;
    $("#stat-pages").textContent = pages;
    $("#stat-snippets").textContent = snippets;
    $("#filter-all-count").textContent = total;
    $("#filter-page-count").textContent = pages;
    $("#filter-snippet-count").textContent = snippets;

    const recent = $("#recent-list");
    recent.replaceChildren();
    if (!total) {
      recent.append(node("div", "empty-inline", "Your saved pages and snippets will appear here."));
    } else {
      state.documents.slice(0, 4).forEach((document) => recent.append(docRow(document)));
    }

    const list = $("#library-list");
    list.replaceChildren();
    const visible = filteredDocuments();
    visible.forEach((document) => list.append(docRow(document)));
    $("#library-summary-count").textContent = visible.length + (visible.length === 1 ? " item" : " items");
    $("#library-empty").hidden = visible.length > 0;
    if (!visible.length) {
      $("#library-empty h3").textContent = total ? "Nothing matches that search" : "No saved items yet";
      $("#library-empty p").textContent = total
        ? "Try a different title, phrase or library filter."
        : "Start with a page you want to remember or a snippet you want to keep close.";
    }
  }

  async function refresh() {
    try {
      const results = await Promise.all([
        request("/documents?limit=500"),
        request("/health")
      ]);
      const library = results[0];
      const health = results[1];
      state.documents = library.documents || [];
      const queue = health.queue || {};
      $("#stat-queue").textContent = Number(queue.pending_jobs || 0) + Number(queue.active_jobs || 0);
      $("#connection-dot").classList.remove("offline");
      $("#connection-dot").classList.add("online");
      $("#connection-label").textContent = "Connected to your library";
      renderDocuments();
    } catch (error) {
      $("#connection-dot").classList.remove("online");
      $("#connection-dot").classList.add("offline");
      $("#connection-label").textContent = "Library unavailable";
      $("#stat-queue").textContent = "—";
      $("#recent-list").replaceChildren(node("div", "empty-inline", "Could not load the local library. Check that the Llamabox API is running, then refresh."));
      $("#library-list").replaceChildren();
      $("#library-empty").hidden = false;
      $("#library-empty h3").textContent = "Couldn’t load your library";
      $("#library-empty p").textContent = error.message;
    }
  }

  function showView(name) {
    const library = name === "library";
    $$(".view").forEach((view) => view.classList.toggle("active", view.id === (library ? "view-library" : "view-home")));
    $$(".nav-link").forEach((link) => link.classList.toggle("active", link.dataset.view === (library ? "library" : "home")));
    $("#crumb-current").textContent = library ? "LIBRARY" : "OVERVIEW";
    if (library) $("#library-query").focus({ preventScroll: true });
  }

  function showToast(message) {
    const toast = $("#toast");
    toast.textContent = message;
    toast.classList.add("show");
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(() => toast.classList.remove("show"), 3300);
  }

  function setCaptureType(type) {
    $("#source-type").value = type;
    $$(".capture-tab").forEach((tab) => {
      const active = tab.dataset.type === type;
      tab.classList.toggle("active", active);
      tab.setAttribute("aria-selected", String(active));
    });
    const page = type === "page";
    $("#content-label").textContent = page ? "PAGE TEXT" : "SNIPPET TEXT";
    $("#capture-content").placeholder = page ? "Paste the article or page text here…" : "Write or paste the passage you want to keep…";
    $("#submit-button").innerHTML = page ? 'Save page <span class="button-arrow">↗</span>' : 'Save snippet <span class="button-arrow">↗</span>';
  }

  function openCapture(type = "page") {
    $("#capture-form").reset();
    $("#capture-date").value = new Date().toISOString().slice(0, 10);
    $("#form-message").textContent = "";
    $("#form-message").classList.remove("error");
    setCaptureType(type);
    $("#capture-dialog").showModal();
    $("#capture-title-input").focus();
  }

  function closeCapture() {
    $("#capture-dialog").close();
  }

  function entityPairs(namedEntities) {
    if (Array.isArray(namedEntities)) return namedEntities;
    if (!namedEntities || typeof namedEntities !== "object") return [];
    return Object.entries(namedEntities).flatMap(([kind, values]) =>
      (Array.isArray(values) ? values : []).map((value) => ({ kind, value }))
    );
  }

  function openDocument(id) {
    $("#detail-title").textContent = "Loading…";
    $("#detail-kind").textContent = "SAVED ITEM";
    $("#detail-meta").replaceChildren();
    $("#detail-content").textContent = "";
    $("#detail-facts").replaceChildren();
    $("#detail-status").replaceChildren();
    $("#detail-link").hidden = true;
    $("#detail-dialog").showModal();
    request("/documents/" + encodeURIComponent(id))
      .then(({ document }) => {
        $("#detail-title").textContent = document.title || "Untitled";
        $("#detail-kind").textContent = typeName(document).toUpperCase();
        $("#detail-meta").replaceChildren(
          node("span", "", displayDate(document.date)),
          node("span", "", String(document.content || "").length.toLocaleString() + " characters")
        );
        if (document.url) {
          try {
            const url = new URL(document.url);
            if (url.protocol === "http:" || url.protocol === "https:") {
              const link = $("#detail-link");
              link.href = url.href;
              link.textContent = "↗  " + url.href;
              link.hidden = false;
            }
          } catch (_) {
            $("#detail-link").hidden = true;
          }
        }
        $("#detail-content").textContent = document.content || "No text saved.";
        const status = node("span", "stage-chip " + (document.pipeline_stage || ""), document.pipeline_stage || "unknown");
        $("#detail-status").append(status);
        if (document.pipeline_error) $("#detail-status").append(node("span", "doc-subtitle", document.pipeline_error));

        const facts = $("#detail-facts");
        const pairs = entityPairs(document.named_entities);
        if (pairs.length) {
          facts.append(node("div", "fact-title", "NAMED ENTITIES"));
          pairs.slice(0, 30).forEach((item) => {
            const label = item.kind ? (item.value + " · " + item.kind) : item.value;
            facts.append(node("span", "fact-chip", label));
          });
        }
        const relations = document.relations && typeof document.relations === "object" ? Object.entries(document.relations) : [];
        if (relations.length) {
          facts.append(node("div", "fact-title", "EXTRACTED RELATIONS"));
          relations.slice(0, 20).forEach(([key, value]) => {
            const parts = key.split("||");
            const line = node("div", "fact-line");
            line.append(node("span", "", (parts[0] || "") + "  →  " + (parts[1] || "").replaceAll("_", " ") + "  →  " + (parts[2] || "")));
            if (value && value.evidence) line.append(node("small", "", "“" + value.evidence + "”"));
            facts.append(line);
          });
        }
      })
      .catch((error) => {
        $("#detail-title").textContent = "Item unavailable";
        $("#detail-content").textContent = error.message;
      });
  }

  function completionText(result) {
    const value = result && result.completion;
    if (typeof value === "string") return value.trim();
    if (value && typeof value === "object") {
      const direct = value.content || value.completion || value.response || value.text;
      if (typeof direct === "string") return direct.trim();
      const choice = value.choices && value.choices[0];
      if (choice) return String(choice.text || (choice.message && choice.message.content) || "").trim();
    }
    return typeof (result && result.message) === "string" ? result.message : "No answer was returned.";
  }

  async function askLibrary(event) {
    event.preventDefault();
    const input = $("#question");
    const query = input.value.trim();
    if (!query) return;
    const button = $("#ask-form button[type=submit]");
    button.disabled = true;
    button.textContent = "Thinking…";
    $("#answer-wrap").hidden = false;
    $("#answer-text").textContent = "Searching your saved knowledge…";
    $("#answer-sources").replaceChildren();
    const answerPromise = request("/search", { method: "POST", body: JSON.stringify({ query }) });
    const sourcePromise = request("/rsearch", { method: "POST", body: JSON.stringify({ query }) });
    const results = await Promise.allSettled([answerPromise, sourcePromise]);
    const answerResult = results[0];
    const sourceResult = results[1];

    if (answerResult.status === "fulfilled") {
      $("#answer-text").textContent = completionText(answerResult.value.result || answerResult.value);
    } else {
      $("#answer-text").textContent = "Search couldn’t finish: " + answerResult.reason.message;
    }
    if (sourceResult.status === "fulfilled") {
      const documents = sourceResult.value.documents || [];
      documents.slice(0, 5).forEach((document, index) => {
        const source = node("button", "source-result");
        source.type = "button";
        const id = String(document.id || "").replace(/^doc:/, "");
        source.append(node("span", "source-index", String(index + 1)));
        const details = node("span");
        details.append(node("strong", "", document.title || "Untitled"));
        details.append(node("small", "", String(document.content || "").slice(0, 170)));
        source.append(details);
        source.addEventListener("click", () => openDocument(id));
        $("#answer-sources").append(source);
      });
      if (!documents.length) $("#answer-sources").append(node("small", "doc-subtitle", "No matching sources found."));
    } else if (answerResult.status === "fulfilled") {
      $("#answer-sources").append(node("small", "doc-subtitle", sourceResult.reason.message));
    }
    button.disabled = false;
    button.innerHTML = 'Ask <span class="button-arrow">↗</span>';
  }

  async function submitMaterial(event) {
    event.preventDefault();
    const type = $("#source-type").value;
    const formData = new FormData(event.currentTarget);
    const payload = {
      title: String(formData.get("title") || "").trim(),
      url: String(formData.get("url") || "").trim(),
      date: formData.get("date"),
      content: String(formData.get("content") || "").trim()
    };
    const button = $("#submit-button");
    const message = $("#form-message");
    button.disabled = true;
    button.textContent = "Saving…";
    message.textContent = "";
    message.classList.remove("error");
    try {
      const result = await request(type === "page" ? "/page" : "/snippet", {
        method: "POST",
        body: JSON.stringify(payload)
      });
      closeCapture();
      showToast((type === "page" ? "Page" : "Snippet") + " queued. It will appear in your library as it’s processed.");
      if (result.job_id) console.info("Llamabox ingestion job:", result.job_id);
      setTimeout(refresh, 900);
    } catch (error) {
      message.textContent = error.message;
      message.classList.add("error");
    } finally {
      button.disabled = false;
      setCaptureType(type);
    }
  }

  function bindEvents() {
    $$(".nav-link").forEach((button) => button.addEventListener("click", () => showView(button.dataset.view)));
    $$("[data-view]").filter((button) => !button.classList.contains("nav-link")).forEach((button) => button.addEventListener("click", () => showView(button.dataset.view)));
    $$("[data-action=capture]").forEach((button) => button.addEventListener("click", () => openCapture()));
    $$("[data-action=close-capture]").forEach((button) => button.addEventListener("click", closeCapture));
    $$("[data-action=close-detail]").forEach((button) => button.addEventListener("click", () => $("#detail-dialog").close()));
    $$(".capture-tab").forEach((tab) => tab.addEventListener("click", () => setCaptureType(tab.dataset.type)));
    $("#capture-form").addEventListener("submit", submitMaterial);
    $("#ask-form").addEventListener("submit", askLibrary);
    $("#library-query").addEventListener("input", (event) => {
      state.query = event.target.value;
      renderDocuments();
    });
    $$(".filter-button").forEach((button) => button.addEventListener("click", () => {
      state.filter = button.dataset.filter;
      $$(".filter-button").forEach((item) => item.classList.toggle("active", item === button));
      renderDocuments();
    }));
    document.addEventListener("keydown", (event) => {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
        event.preventDefault();
        showView("library");
        $("#library-query").focus();
      }
      if (event.key === "Escape") {
        if ($("#capture-dialog").open) closeCapture();
        if ($("#detail-dialog").open) $("#detail-dialog").close();
      }
    });
  }

  bindEvents();
  refresh();
})();
