/*
Script   : Gov-Shutdown page renderer
FileName : app.js
Author   : Philippe Addelia
Created  : 2026-12-02 14:30 EST
Version  : 1.0.2
Purpose  : Loads data/latest.json and data/history.json and renders the page. ASCII only.
*/
(function () {
  "use strict";

  var NS = "http://www.w3.org/2000/svg";

  function $(id) { return document.getElementById(id); }

  function pct(p, digits) {
    if (p === null || p === undefined || isNaN(p)) { return "--"; }
    return (p * 100).toFixed(digits === undefined ? 0 : digits) + "%";
  }

  function fmtDate(iso, withTime) {
    if (!iso) { return "--"; }
    var d = new Date(iso);
    if (isNaN(d.getTime())) { return iso; }
    var opts = { year: "numeric", month: "short", day: "numeric" };
    if (withTime) { opts.hour = "numeric"; opts.minute = "2-digit"; opts.timeZoneName = "short"; }
    return d.toLocaleString(undefined, opts);
  }

  function fmtNum(n) {
    if (n === null || n === undefined) { return "--"; }
    return Number(n).toLocaleString(undefined, { maximumFractionDigits: 0 });
  }

  function daysUntil(dateStr) {
    var target = new Date(dateStr + "T00:00:00");
    var today = new Date();
    today.setHours(0, 0, 0, 0);
    return Math.round((target - today) / 86400000);
  }

  function getJson(url) {
    return fetch(url + "?t=" + Date.now(), { cache: "no-store" }).then(function (r) {
      if (!r.ok) { throw new Error(url + " - HTTP " + r.status); }
      return r.json();
    });
  }

  // Mirrors Get-ShutdownRiskLevel; used only if latest.json has no kpi block
  function riskLevel(p, possibleFrom, likelyFrom) {
    if (p === null || p === undefined || isNaN(p)) { return { label: "No data", color: "grey" }; }
    if (p >= likelyFrom) { return { label: "Likely", color: "red" }; }
    if (p >= possibleFrom) { return { label: "Possible", color: "yellow" }; }
    return { label: "Unlikely", color: "green" };
  }

  function renderKpi(d) {
    var c = d.consensus || {};
    var k = d.kpi || {};
    var possibleFrom = k.possibleFrom !== undefined ? k.possibleFrom : 0.25;
    var likelyFrom = k.likelyFrom !== undefined ? k.likelyFrom : 0.60;
    var r = k.label ? { label: k.label, color: k.color } : riskLevel(c.probability, possibleFrom, likelyFrom);
    $("kpi").className = "kpi kpi-" + (r.color || "grey");
    $("meter").className = "meter meter-" + (r.color || "grey");
    $("kpiLabel").textContent = r.label;
    $("kpiPossible").textContent = Math.round(possibleFrom * 100);
    $("kpiLikely").textContent = Math.round(likelyFrom * 100);
    document.title = r.label + " (" + pct(c.probability) + ") - US Gov Shutdown Sentiment";
  }

  function renderLatest(d) {
    var c = d.consensus || {};
    renderKpi(d);
    renderNews(d);
    renderFiscal(d);
    $("appVersion").textContent = "v" + (d.version || "1.0.2");
    $("horizon").textContent = d.horizonDays || 28;
    $("consensusPct").textContent = pct(c.probability);
    $("meterFill").style.width = c.probability ? (c.probability * 100).toFixed(1) + "%" : "0";
    $("meter").setAttribute("aria-label", "Consensus probability " + pct(c.probability, 1));
    $("confidence").textContent = c.confidence || "--";
    $("sourceCount").textContent = c.sourceCount !== undefined ? c.sourceCount : "--";
    $("median").textContent = pct(c.median, 1);
    $("spread").textContent = c.spread !== null && c.spread !== undefined ? (c.spread * 100).toFixed(1) + " pts" : "--";

    if (d.nextDeadline && d.nextDeadline.date) {
      var n = daysUntil(d.nextDeadline.date);
      var when = n > 0 ? "in " + n + " days" : (n === 0 ? "today" : n * -1 + " days ago");
      $("deadline").textContent = fmtDate(d.nextDeadline.date + "T12:00:00") + " (" + when + ")";
      $("deadline").title = d.nextDeadline.label || "";
    }

    $("updated").textContent = d.generatedAt
      ? "Updated " + fmtDate(d.generatedAt, true) + " - window ends " + fmtDate(d.windowEnd)
      : "Awaiting first scheduled run.";

    var body = $("sourceRows");
    body.textContent = "";
    (d.sources || []).forEach(function (s) {
      var tr = document.createElement("tr");
      var cells = [
        { text: s.source },
        { text: pct(s.probability, 1), cls: "num pct" },
        { text: s.market, href: s.url },
        { text: fmtDate(s.endDate) },
        { text: s.volume !== null && s.volume !== undefined ? fmtNum(s.volume) + " " + (s.volumeUnit || "") : "--", cls: "num" },
        { text: s.weight !== undefined ? Number(s.weight).toFixed(2) : "--", cls: "num" }
      ];
      cells.forEach(function (cell) {
        var td = document.createElement("td");
        if (cell.cls) { td.className = cell.cls; }
        if (cell.href) {
          var a = document.createElement("a");
          a.href = cell.href;
          a.rel = "noopener";
          a.target = "_blank";
          a.textContent = cell.text || cell.href;
          td.appendChild(a);
        } else {
          td.textContent = cell.text;
        }
        tr.appendChild(td);
      });
      body.appendChild(tr);
    });
    if (!d.sources || d.sources.length === 0) {
      var tr0 = document.createElement("tr");
      var td0 = document.createElement("td");
      td0.colSpan = 6;
      td0.textContent = "No source data yet.";
      tr0.appendChild(td0);
      body.appendChild(tr0);
    }

    var skipped = d.skipped || [];
    if (skipped.length) {
      var ul = $("skippedList");
      ul.textContent = "";
      skipped.forEach(function (k) {
        var li = document.createElement("li");
        li.textContent = k.source + ": " + k.reason;
        ul.appendChild(li);
      });
      $("skippedBox").hidden = false;
    }
  }

  function ago(iso) {
    var mins = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
    if (isNaN(mins)) { return ""; }
    if (mins < 60) { return mins + " min ago"; }
    if (mins < 1440) { return Math.round(mins / 60) + " h ago"; }
    return Math.round(mins / 1440) + " d ago";
  }

  function renderNews(d) {
    var items = d.headlines || [];
    if (!items.length) { return; }
    var ul = $("newsList");
    ul.textContent = "";
    items.forEach(function (n) {
      var li = document.createElement("li");
      var a = document.createElement("a");
      a.href = n.url;
      a.rel = "noopener";
      a.target = "_blank";
      a.textContent = n.title;
      var meta = document.createElement("span");
      meta.className = "meta";
      meta.textContent = (n.source || "") + (n.published ? " - " + ago(n.published) : "");
      li.appendChild(a);
      li.appendChild(meta);
      ul.appendChild(li);
    });
    $("newsSection").hidden = false;
  }

  function money(n) {
    if (n === null || n === undefined || isNaN(n)) { return "--"; }
    var a = Math.abs(n);
    if (a >= 1e12) { return "$" + (n / 1e12).toFixed(2) + "T"; }
    if (a >= 1e9) { return "$" + (n / 1e9).toFixed(0) + "B"; }
    return "$" + (n / 1e6).toFixed(0) + "M";
  }

  function renderFiscal(d) {
    var f = d.fiscal;
    if (!f) { return; }
    $("fDebt").textContent = money(f.debtTotal);
    $("fLimit").textContent = money(f.debtLimit);
    $("fHeadroom").textContent = money(f.headroom);
    $("fCash").textContent = money(f.cash);
    var dates = [];
    if (f.debtDate) { dates.push("debt as of " + f.debtDate); }
    if (f.limitDate) { dates.push("limit as of " + f.limitDate); }
    if (f.cashDate) { dates.push("cash as of " + f.cashDate); }
    $("fDates").textContent = dates.join(", ");
    $("fiscal").hidden = false;
  }

  function el(name, attrs, text) {
    var e = document.createElementNS(NS, name);
    Object.keys(attrs || {}).forEach(function (k) { e.setAttribute(k, attrs[k]); });
    if (text !== undefined) { e.textContent = text; }
    return e;
  }

  function renderTrend(history) {
    var box = $("trend");
    box.textContent = "";
    var pts = (history || []).filter(function (h) { return h.probability !== null && h.probability !== undefined; });
    if (pts.length < 2) {
      var p = document.createElement("p");
      p.className = "empty";
      p.textContent = "The trend line appears after two daily runs.";
      box.appendChild(p);
      return;
    }

    var W = 900, H = 220, L = 40, R = 12, T = 12, B = 28;
    var peak = Math.max.apply(null, pts.map(function (x) { return x.probability; }));
    var step = peak <= 0.5 ? 0.1 : 0.2;
    var maxP = Math.min(1, Math.max(0.4, Math.ceil((peak + 0.001) / step) * step));
    var x = function (i) { return L + (i * (W - L - R)) / (pts.length - 1); };
    var y = function (v) { return T + (1 - v / maxP) * (H - T - B); };

    var svg = el("svg", { viewBox: "0 0 " + W + " " + H, role: "img",
      "aria-label": "Consensus probability by day, " + pts[0].date + " to " + pts[pts.length - 1].date });

    for (var g = 0; g <= maxP + 1e-9; g += step) {
      svg.appendChild(el("line", { x1: L, x2: W - R, y1: y(g), y2: y(g), "class": "axis" }));
      svg.appendChild(el("text", { x: L - 6, y: y(g) + 4, "text-anchor": "end", "class": "lbl" }, Math.round(g * 100) + "%"));
    }

    var d = pts.map(function (h, i) { return (i ? "L" : "M") + x(i).toFixed(1) + " " + y(h.probability).toFixed(1); }).join(" ");
    svg.appendChild(el("path", { d: d, "class": "line" }));

    var last = pts[pts.length - 1];
    var lastDot = el("circle", { cx: x(pts.length - 1), cy: y(last.probability), r: 4, "class": "dot" });
    lastDot.appendChild(el("title", {}, last.date + ": " + pct(last.probability, 1)));
    svg.appendChild(lastDot);

    svg.appendChild(el("text", { x: L, y: H - 8, "class": "lbl" }, pts[0].date));
    svg.appendChild(el("text", { x: W - R, y: H - 8, "text-anchor": "end", "class": "lbl" }, last.date));
    box.appendChild(svg);
  }

  getJson("data/latest.json").then(renderLatest).catch(function (e) {
    $("updated").textContent = "Could not load data: " + e.message;
  });
  getJson("data/history.json").then(renderTrend).catch(function () { renderTrend([]); });
})();
