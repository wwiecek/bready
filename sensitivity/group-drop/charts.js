// Render both rank charts from the empirical summaries embedded by the report.
(() => {
  const get = id => document.getElementById(id);
  const data = JSON.parse(get("rank-data").textContent);
  const state = {experiments: "A0", removal: "20", interval: "90"};
  const ink = "#19303d", muted = "#526a75", teal = "#087e7d", red = "#ba5755";
  const intervalColours = {95: "#cee8e5", 90: "#8dc9c3", 80: "#459e98"};

  function draw(svg, type, attrs, label) {
    const node = document.createElementNS("http://www.w3.org/2000/svg", type);
    Object.entries(attrs).forEach(([key, value]) => node.setAttribute(key, value));
    if (label !== undefined) node.textContent = label;
    svg.append(node);
    return node;
  }

  function line(svg, x1, y1, x2, y2, stroke) {
    draw(svg, "line", {x1, y1, x2, y2, stroke});
  }

  function text(svg, x, y, label, attrs = {}) {
    draw(svg, "text", {x, y, fill: muted, "font-size": 13, "text-anchor": "middle",
                       ...attrs}, label);
  }

  function rankChart(id, setting, sampled, bound) {
    const svg = get("rank-chart");
    svg.replaceChildren();
    draw(svg, "title", {id: "rank-svg-title"},
         `${id}: changes from baseline rank for all 101 countries`);
    const countries = data.countries;
    const left = 57, right = 1139, top = 45, bottom = 336;
    const width = (right - left) / countries.length;
    const y = change => top + (bound - change) / (2 * bound) * (bottom - top);
    const zero = y(0);
    const bounds = sampled ? data.intervals[id][setting][state.interval] :
      data.extremes[id][setting];
    const means = sampled ? data.means[id][setting] : null;

    for (let value = -bound; value <= bound; value++) {
      const py = y(value);
      line(svg, left, py, right, py, value % 5 === 0 ? "#c4d1d5" : "#edf2f2");
      if (value % 5 === 0) {
        text(svg, left - 8, py + 4, value, {"text-anchor": "end"});
      }
    }
    text(svg, (left + right) / 2, 15, "Baseline rank", {"font-size": 14});
    text(svg, 15, (top + bottom) / 2, "Change in rank (places)",
         {transform: `rotate(-90 15 ${(top + bottom) / 2})`, "font-size": 14});
    countries.forEach(({iso3, rank}, i) => {
      const col = left + i * width;
      const x = col + width / 2;
      const low = bounds.low[i], high = bounds.high[i];
      const major = i % 10 === 0 ? "#869ca4" : i % 5 === 0 ? "#b0c1c5" : "#e4eded";
      line(svg, col, top, col, bottom, major);
      text(svg, x + 3, bottom + 6, iso3, {"text-anchor": "start", "font-size": 9.5,
        transform: `rotate(90 ${x + 3} ${bottom + 6})`});
      if ((i + 1) % 5 === 0) {
        text(svg, x, top - 9, rank, {"font-size": 11});
        line(svg, x, top - 5, x, top, "#869ca4");
      }
      const bar = (lo, hi, fill, padding) => {
        if (lo === hi) return;
        draw(svg, "rect", {x: col + padding, y: y(hi), width: width - 2 * padding,
                           height: y(lo) - y(hi), fill, "fill-opacity": 0.9});
      };
      if (sampled) {
        bar(low, high, "#a6d7d1", 0.55);
        draw(svg, "circle", {cx: x, cy: y(means[i]), r: 2, fill: "#07565c"});
      } else {
        bar(low, 0, red, width * 0.14);
        bar(0, high, teal, width * 0.14);
      }
    });
    line(svg, left, zero, right, zero, "#647784");
    line(svg, right, top, right, bottom, "#dce7e8");
    text(svg, (left + right) / 2, 394, "Countries in baseline rank order", {"font-size": 14});
  }

  function topChart(id, setting) {
    const svg = get("top-chart");
    svg.replaceChildren();
    draw(svg, "title", {id: "top-svg-title"},
         `${id}: absolute ranks for the 20 highest-ranked countries at baseline`);
    const top = data.top[id][setting];
    const single = Array.isArray(top.rank);
    const left = 202, right = 643, first = 53, step = 28, bottom = 609;
    const x = rank => left + (rank - 1) / 24 * (right - left);
    const format = value => Number(value.toFixed(2));
    let overflow = false;

    for (let rank = 1; rank <= 25; rank++) {
      const major = rank === 1 || rank % 5 === 0;
      line(svg, x(rank), first - 16, x(rank), bottom, major ? "#c7d5d7" : "#eaf0f0");
      if (major) text(svg, x(rank), bottom + 17, rank);
    }
    data.countries.slice(0, 20).forEach(({economy, rank}, i) => {
      const y = first + i * step;
      text(svg, left - 13, y + 5, economy, {"text-anchor": "end", fill: ink});
      line(svg, left, y + step / 2, right, y + step / 2, "#edf2f2");
      const row = draw(svg, "g", {});
      const description = [`${economy} · baseline rank ${rank}`];
      const arrow = () => {
        overflow = true;
        draw(row, "path", {d: `M ${right + 5} ${y} h 11 m -4 -4 l 4 4 -4 4`,
                           stroke: teal, "stroke-width": 1.8, fill: "none"});
      };

      if (single) {
        const result = top.rank[i];
        description.push(`Rank after removal: ${format(result)}`);
        if (result > 25) {
          arrow();
          text(row, right + 19, y + 4, format(result),
               {"text-anchor": "start", "font-size": 10, fill: teal});
        } else draw(row, "circle", {cx: x(result), cy: y, r: 5.5, fill: teal});
      } else {
        [95, 90, 80].forEach((level, index) => {
          const low = top[level].low[i], high = top[level].high[i];
          const height = 22 - index * 6;
          description.push(`${level}%: ${format(low)}–${format(high)}`);
          if (low <= 25) {
            draw(row, "rect", {x: x(low), y: y - height / 2,
              width: Math.max(1.4, x(Math.min(25, high)) - x(low)),
              height, fill: intervalColours[level]});
          }
          if (high > 25 && level === 95) arrow();
        });
      }

      const bx = x(rank);
      draw(row, "path", {d: `M ${bx} ${y - 4} l 4 4 -4 4 -4 -4 Z`,
                         fill: ink, stroke: single ? "white" : "none", "stroke-width": 1});
      draw(row, "title", {}, description.join("\n"));
    });
    text(svg, (left + right) / 2, bottom + 35, "Rank among all 101 countries");
    get("top-interval-legend").hidden = single;
    get("top-result-legend").hidden = !single;
    get("top-overflow").hidden = !overflow;
  }

  function update() {
    const [id, pillar] = state.experiments.split(".");
    const removed = ["A0", "A1", "A2"].includes(id);
    const weighted = id.startsWith("B");
    const sampled = removed || weighted;
    const setting = removed ? state.removal : pillar || "all";
    const values = data.metrics[id][setting];
    const count = values.n.toLocaleString("en-GB");
    get("removal").hidden = !removed;
    get("interval").hidden = !sampled;
    get("bar-legend").hidden = sampled;
    const pillarName = pillar ? data.pillars[Number(pillar) - 1] : null;
    get("chart-title").textContent = pillarName ?
      `${state.experiments}: ${pillarName} pillar` :
      document.querySelector("#experiments [aria-pressed=true]").textContent.trim();
    let description;
    if (removed) {
      const group = {A0: "indicators", A1: "subcategories", A2: "categories"}[id];
      description = `In each draw, eligible ${group} were removed at random within each topic–pillar pair (${values.groupPercent} overall). The points freed up went to the remaining components.`;
    } else if (weighted) {
      const range = {B1: "0.67 and 1.5", B2: "0.5 and 2", B3: "0.25 and 4"}[id];
      description = range ?
        `Weights at every level, from topics to indicators, were multiplied by random factors (95% between ${range}), then rescaled within each group.` :
        "In each draw, weights varied most for topics and pillars, less for categories and subcategories, and least for indicators.";
    } else {
      const omission = {
        A3: "Each topic was removed in turn, across all three pillars.",
        A4: "Every combination of two topics was removed in turn, across all three pillars.",
        A5: `The ${pillarName} pillar was removed across all topics.`,
        A6: "One pillar was removed from one topic at a time, trying every topic–pillar pair.",
        A7: "Every combination of two topic–pillar pairs was removed in turn."
      }[id];
      description = `${omission} The remaining topic–pillar pairs were given equal weight.`;
    }
    get("scenario-description").textContent = description;
    const intervalCaption = `Central ${state.interval}% of rank changes, with dots for means.`;
    get("caption").textContent = sampled ?
      `${intervalCaption} ${weighted ? "B1–B4 share a vertical scale." :
        "Positive values mean a rise in rank."}` :
      pillar ? "Bars show each country’s change in rank." :
        `Bars show each country’s largest fall and largest rise in rank across ${count} scenarios.`;
    get("median-max").textContent = values.median;
    get("maximum-max").textContent = values.maximum;
    get("rank-stat-note").textContent = pillar ? "Single omission scenario" :
      `Averaged over ${count} ${sampled ? "draws" : "scenarios"}`;
    rankChart(id, setting, sampled, weighted ? data.weightBound : data.removalBound);
    topChart(id, setting);
  }

  Object.keys(state).forEach(group => {
    const buttons = document.querySelectorAll("#" + group + " button");
    buttons.forEach(button => button.addEventListener("click", () => {
      state[group] = button.value;
      buttons.forEach(item => item.setAttribute("aria-pressed", item === button));
      update();
    }));
  });
  document.querySelector('a[href="#weight-methodology"]').addEventListener("click", () => {
    get("weight-methodology").open = true;
  });
  update();
})();
