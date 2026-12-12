// Build the drill-down from the weights embedded in the standalone HTML.
(() => {
  const payload = JSON.parse(document.getElementById("weight-data").textContent);
  const index = new Map(payload.nodes.map(node => [node.id, node]));
  const children = new Map();
  for (const node of payload.nodes) {
    if (!children.has(node.parent)) children.set(node.parent, []);
    children.get(node.parent).push(node);
  }
  const differences = new Map();
  for (const {iso3, id, points} of payload.effective) {
    if (!differences.has(iso3)) differences.set(iso3, new Map());
    differences.get(iso3).set(id, points);
  }
  const topicNames = new Map(payload.topics.map(row => [row.topic, row.topic_name]));
  const economySelect = document.getElementById("weight-economy");
  const breadcrumb = document.getElementById("weight-breadcrumb");
  const summary = document.getElementById("weight-summary");
  const detail = document.getElementById("weight-detail");
  const grid = document.getElementById("weight-grid");
  const gridButtons = new Map();
  const levelNames = ["", "", "Category", "Subcategory", "Indicator", "Subindicator"];
  const number = new Intl.NumberFormat("en-GB", {maximumFractionDigits: 3});
  let selected = "BE/1";

  function element(tag, label, className) {
    const node = document.createElement(tag);
    if (label !== null) node.textContent = label;
    if (className) node.className = className;
    return node;
  }

  function selectNode(id, focus = false) {
    selected = id;
    render();
    if (focus) breadcrumb.lastElementChild.focus();
  }

  function link(label, id) {
    const button = element("button", label, "weight-link");
    button.type = "button";
    button.addEventListener("click", () => selectNode(id, true));
    return button;
  }

  function percent(value) {
    return value === null ? "—" : number.format(value) + "%";
  }

  function share(points, parent) {
    return parent > 0 ? 100 * points / parent : null;
  }

  function cellLabel(id) {
    const [topic, pillar] = id.split("/");
    return topicNames.get(topic) + " · " + payload.pillars[Number(pillar) - 1];
  }

  function header(table, labels) {
    const row = table.createTHead().insertRow();
    for (const label of labels) {
      const th = element("th", label);
      th.scope = "col";
      row.append(th);
    }
  }

  for (const {iso3, economy} of payload.economies) {
    economySelect.add(new Option(economy, iso3));
  }
  economySelect.addEventListener("change", render);
  document.getElementById("weight-example").addEventListener("click", () => {
    economySelect.value = "HKG";
    selectNode("TAXATION/1/1.2", true);
  });

  header(grid, ["Topic", ...payload.pillars]);
  const overview = grid.createTBody();
  for (const [topic, topicName] of topicNames) {
    const row = overview.insertRow();
    const th = element("th", topicName);
    th.scope = "row";
    row.append(th);
    payload.pillars.forEach((pillar, j) => {
      const id = topic + "/" + (j + 1);
      const button = element("button", "3.33%");
      button.type = "button";
      button.setAttribute("aria-label", topicName + ", " + pillar + ", 3.33%");
      button.addEventListener("click", () => selectNode(id, true));
      row.insertCell().append(button);
      gridButtons.set(id, button);
    });
  }

  function render() {
    const parts = selected.split("/");
    const root = parts.slice(0, 2).join("/");
    const compare = economySelect.value !== "";
    const effective = differences.get(economySelect.value);
    const points = node => effective?.get(node.id) ?? node.nominal;
    for (const [id, button] of gridButtons) {
      button.setAttribute("aria-pressed", id === root ? "true" : "false");
    }

    breadcrumb.replaceChildren();
    for (let depth = 2; depth <= parts.length; depth++) {
      const id = parts.slice(0, depth).join("/");
      const label = depth === 2 ? cellLabel(id) : index.get(id).label;
      if (depth > 2) breadcrumb.append(element("span", "›"));
      if (id === selected) {
        const current = element("strong", label);
        current.tabIndex = -1;
        current.setAttribute("aria-current", "location");
        breadcrumb.append(current);
      } else {
        breadcrumb.append(link(label, id));
      }
    }

    const parent = index.get(selected);
    const parentNominal = parts.length === 2 ? 100 : parent.nominal;
    const parentEffective = parts.length === 2 ? 100 : points(parent);
    summary.textContent = "This branch has " + number.format(parent.nominal)
      + " template points" + (compare ? " and " + number.format(points(parent))
      + " effective points" : "") + " in the topic–pillar cell.";

    const rows = children.get(selected) ?? [parent];
    detail.replaceChildren();
    const headings = [levelNames[rows[0].depth - 1], "Points in cell",
      "Share of parent", "Overall weight"];
    if (compare) headings.splice(1, 1, "Template points", "Effective points");
    headings.push("Relative size");
    header(detail, headings);
    const body = detail.createTBody();
    const max = Math.max(1, ...rows.flatMap(node => [node.nominal, points(node)]));
    for (const node of rows) {
      const row = body.insertRow();
      const name = row.insertCell();
      name.append(children.has(node.id) ? link(node.label, node.id) : element("span", node.label));
      if (node.depth === 5) name.append(element("small", node.id.split("/").at(-1), "weight-id"));
      const difference = Math.abs(points(node) - node.nominal) > 1e-8;
      const showNumber = (label, highlight = false) => {
        const cell = row.insertCell();
        cell.className = "weight-numeric" + (highlight ? " weight-accent" : "");
        cell.textContent = label;
      };
      showNumber(number.format(node.nominal));
      if (compare) showNumber(number.format(points(node)), difference);
      showNumber(percent(share(points(node), compare ? parentEffective : parentNominal)));
      showNumber(percent(points(node) / 30));
      const graphic = row.insertCell();
      graphic.className = "weight-bar-cell";
      graphic.setAttribute("aria-hidden", "true");
      const templateBar = element("div", null, "weight-bar weight-bar-template");
      templateBar.style.width = 100 * node.nominal / max + "%";
      graphic.append(templateBar);
      if (compare) {
        const economyBar = element("div", null, "weight-bar weight-bar-economy");
        economyBar.style.width = 100 * points(node) / max + "%";
        graphic.append(economyBar);
      }
    }
  }

  render();
})();
