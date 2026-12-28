(() => {
  "use strict";

  const byId = (id) => document.getElementById(id);
  const { topics, economies, explained } = JSON.parse(byId("pca-data").textContent);
  const scatter = byId("pca-scatter");
  const radar = byId("pca-radar");
  const select = byId("pca-economy");
  const low = Math.min(...economies.map(({ overall }) => overall));
  const high = Math.max(...economies.map(({ overall }) => overall));
  const ink = "#19303d";
  const teal = "#096769";
  const grid = "#dce7e8";
  const format = (number) => number.toFixed(1).replace("-", "−");

  function draw(parent, tag, attributes, label) {
    const element = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [key, value] of Object.entries(attributes)) {
      element.setAttribute(key, value);
    }
    if (label !== undefined) element.textContent = label;
    parent.append(element);
    return element;
  }

  function colour(score) {
    const fraction = (score - low) / (high - low);
    const start = [162, 196, 190];
    const end = [9, 61, 83];
    const channels = start.map((channel, i) => Math.round(
      channel + fraction * (end[i] - channel)
    ));
    return `rgb(${channels.join(", ")})`;
  }

  byId("pca-gradient").style.background = `linear-gradient(90deg, ${colour(low)}, ${colour(high)})`;
  byId("pca-low").textContent = format(low);
  byId("pca-high").textContent = format(high);

  // Use the same distance per score point on both component axes.
  const limits = ["pc1", "pc2"].map((component) => 5 * Math.ceil(
    (Math.max(...economies.map((economy) => Math.abs(economy[component]))) + 2) / 5
  ));
  const left = 48;
  const right = 527;
  const top = 13;
  const bottom = 336;
  const units = Math.min((right - left) / (2 * limits[0]),
                         (bottom - top) / (2 * limits[1]));
  const x = (value) => (left + right) / 2 + units * value;
  const y = (value) => (top + bottom) / 2 - units * value;
  const xMin = x(-limits[0]);
  const xMax = x(limits[0]);
  const yMin = y(limits[1]);
  const yMax = y(-limits[1]);

  const axis = draw(scatter, "g", { "aria-hidden": "true", "font-size": 12 });
  for (let tick = -Math.floor(limits[0] / 10) * 10; tick <= limits[0]; tick += 10) {
    draw(axis, "line", { x1: x(tick), x2: x(tick), y1: yMin, y2: yMax,
      stroke: tick === 0 ? "#8aa5aa" : grid });
    draw(axis, "text", { x: x(tick), y: yMax + 18, "text-anchor": "middle" }, tick);
  }
  for (let tick = -Math.floor(limits[1] / 10) * 10; tick <= limits[1]; tick += 10) {
    draw(axis, "line", { x1: xMin, x2: xMax, y1: y(tick), y2: y(tick),
      stroke: tick === 0 ? "#8aa5aa" : grid });
    draw(axis, "text", { x: xMin - 8, y: y(tick) + 4, "text-anchor": "end" }, tick);
  }
  draw(axis, "rect", { x: xMin, y: yMin, width: xMax - xMin, height: yMax - yMin,
    fill: "none", stroke: grid });
  draw(axis, "text", { x: x(0), y: yMax + 40, "text-anchor": "middle", "font-size": 14 },
    `PC1 (${format(explained[0])}% of variance)`);
  draw(axis, "text", { transform: `translate(15,${y(0)}) rotate(-90)`,
    "text-anchor": "middle", "font-size": 14 },
    `PC2 (${format(explained[1])}% of variance)`);

  const points = new Map();
  let selected = economies.find((economy) => economy.rank === 1);
  let shown;
  for (const economy of economies) {
    select.add(new Option(economy.economy, economy.iso3));
    const point = draw(scatter, "g", {
      class: "pca-point", role: "button", tabindex: "-1",
      "aria-label": `${economy.economy}, overall score ${format(economy.overall)}`,
      "aria-pressed": "false"
    });
    draw(point, "circle", { cx: x(economy.pc1), cy: y(economy.pc2), r: 5.1,
      fill: colour(economy.overall), stroke: "white", "stroke-width": 0.85 });
    point.addEventListener("pointerenter", () => showEconomy(economy));
    point.addEventListener("pointerleave", () => showEconomy(selected));
    point.addEventListener("click", () => chooseEconomy(economy));
    point.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        chooseEconomy(economy);
      }
    });
    points.set(economy.iso3, { economy, point });
  }

  const halo = draw(scatter, "circle", { r: 8, fill: "none", stroke: ink,
    "stroke-width": 1.2, "pointer-events": "none", "aria-hidden": "true" });

  function radarPosition(i, score) {
    const angle = 2 * Math.PI * i / topics.length;
    const radius = 139 * score / 100;
    return [240 + radius * Math.sin(angle), 195 - radius * Math.cos(angle)];
  }

  function outline(values) {
    return values.map((value, i) => radarPosition(i, value).join(",")).join(" ");
  }

  for (const tick of [25, 50, 75, 100]) {
    draw(radar, "polygon", { points: outline(topics.map(() => tick)),
      fill: "none", stroke: grid });
  }
  topics.forEach((topic, i) => {
    const [x2, y2] = radarPosition(i, 100);
    draw(radar, "line", { x1: 240, y1: 195, x2, y2, stroke: grid });
    const [tx, ty] = radarPosition(i, 107);
    const anchor = i === 0 || i === 5 ? "middle" : i < 5 ? "start" : "end";
    const label = draw(radar, "text", { x: tx, y: ty - (i === 0 ? 12 : 0),
      "text-anchor": anchor, "font-size": 13 });
    topic.split(" ").forEach((word, j) => {
      draw(label, "tspan", { x: tx, dy: j === 0 ? 0 : 15 }, word);
    });
  });

  const trace = draw(radar, "polygon", { fill: "#096769", "fill-opacity": 0.12,
    stroke: teal, "stroke-width": 2, "stroke-linejoin": "round" });
  for (const tick of [0, 25, 50, 75, 100]) {
    const [, ty] = radarPosition(0, tick);
    draw(radar, "text", { x: 247, y: ty + 4, "font-size": 10, stroke: "white",
      "stroke-width": 3, "paint-order": "stroke" }, tick);
  }
  const vertices = topics.map(() => {
    const vertex = draw(radar, "circle", { r: 3.7, fill: teal, stroke: "white" });
    return { vertex, title: draw(vertex, "title", {}) };
  });

  function showEconomy(economy) {
    if (economy === shown) return;
    shown = economy;
    halo.setAttribute("cx", x(economy.pc1));
    halo.setAttribute("cy", y(economy.pc2));
    byId("pca-economy-name").textContent = economy.economy;
    byId("pca-economy-summary").textContent =
      `Rank ${economy.rank} · Overall ${format(economy.overall)} · ` +
      `PC1 ${format(economy.pc1)} · PC2 ${format(economy.pc2)}`;
    radar.setAttribute("aria-label", `${economy.economy} topic scores. ` +
      topics.map((topic, i) => `${topic} ${format(economy.topics[i])}`).join(", "));
    trace.setAttribute("points", outline(economy.topics));
    vertices.forEach(({ vertex, title }, i) => {
      const value = economy.topics[i];
      const [cx, cy] = radarPosition(i, value);
      vertex.setAttribute("cx", cx);
      vertex.setAttribute("cy", cy);
      title.textContent = `${topics[i]}: ${format(value)}`;
    });
  }

  function chooseEconomy(economy) {
    points.get(selected.iso3).point.setAttribute("aria-pressed", "false");
    selected = economy;
    points.get(economy.iso3).point.setAttribute("aria-pressed", "true");
    select.value = economy.iso3;
    showEconomy(economy);
  }

  select.addEventListener("change", () => chooseEconomy(points.get(select.value).economy));
  chooseEconomy(selected);
})();
